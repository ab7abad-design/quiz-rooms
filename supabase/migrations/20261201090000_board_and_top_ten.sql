-- Step 23, A5: top ten and the category board as designed.
-- * Questions per board level: mode param board_questions_per_level (1 or 2,
--   starts at 1); room_board gets a slot per question.
-- * Each used tile keeps who won it (null = burned, no points).
-- * Board lifelines only for who answers on this turn; «freeze» only where
--   the question can pass; «swap» only within the level and only with a
--   spare question (it used to take another level's question).
-- * No «swap» in top ten with locked or rotating answers.
-- * The rule card gets the team's shared attempts.

update public.game_modes
   set params = jsonb_build_object('board_questions_per_level', 1) || params
 where delivery = 'board_turns';

create or replace function public.board_questions_per_level(room uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select least(2, greatest(1, case when jsonb_typeof(m.params -> 'board_questions_per_level') = 'number'
                                     then (m.params ->> 'board_questions_per_level')::numeric::int else 1 end))
      from public.rooms r join public.game_modes m on m.id = r.mode_id
     where r.id = room), 1)
$$;
revoke execute on function public.board_questions_per_level(uuid) from public, anon, authenticated;

alter table public.room_board add column slot int not null default 1 check (slot > 0);
-- The winning side: a team number, or a player's id in solo play.
alter table public.room_board add column winner text;
alter table public.room_board drop constraint room_board_pkey;
alter table public.room_board add primary key (room_id, category_id, level, slot);

create or replace function public.board_category_complete(room uuid, category uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select cardinality(public.board_levels_of(room)) > 0
     and not exists (
       select 1 from unnest(public.board_levels_of(room)) lv
        where (select count(*) from public.game_board_pool(room, category, lv, null, false))
              < public.board_questions_per_level(room))
$$;
revoke execute on function public.board_category_complete(uuid, uuid) from public, anon, authenticated;

create or replace function public.game_board_start(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  cnt int;
  lv int;
  cats uuid[];
begin
  select * into r from public.rooms where id = room for update;
  cnt := coalesce(r.category_count, public.setting_int('room.category_count_default'));
  lv := case when r.host_id is null then 3 else public.user_limit(r.host_id, 'board_levels') end;

  cats := array(select k.category_id from public.room_category_picks k
                 where k.room_id = room and public.board_category_complete(room, k.category_id)
                 group by k.category_id order by min(k.created_at));
  cats := cats[1:cnt];
  cats := cats || array(
    select qc.id from public.question_categories qc
     where qc.group_id = any (r.group_ids) and qc.enabled and not (qc.id = any (cats))
       and (r.host_id is null or public.can_pick_category(r.host_id, qc.id))
       and public.board_category_complete(room, qc.id)
     order by random()
     limit greatest(cnt - coalesce(array_length(cats, 1), 0), 0));

  delete from public.room_board where room_id = room;
  insert into public.room_board (room_id, category_id, level, slot, points, col, state)
  select room, c.cat, bl.level, s.slot, bl.points, c.ord::int,
         case when (select count(*) from public.game_board_pool(room, c.cat, bl.level, null, false)) >= s.slot
              then 'open' else 'empty' end
    from unnest(cats) with ordinality as c(cat, ord)
    cross join (select level, points from public.board_levels
                 where mode_id = r.mode_id order by level limit lv) bl
    cross join generate_series(1, public.board_questions_per_level(room)) as s(slot);

  delete from public.room_rounds where room_id = room;
  update public.room_players set phase_ready = null where room_id = room;
  update public.rooms
     set total_rounds = (select count(*) from public.room_board where room_id = room and state = 'open'),
         round = 0, board_turn = 0, leader_ids = '{}',
         board_order = case when r.teams_enabled
           then array(select distinct p.team::text from public.room_players p
                       where p.room_id = room and p.status = 'active' and p.team is not null)
           else array(select p.user_id::text from public.room_players p
                       where p.room_id = room and p.status = 'active') end,
         phase = 'intro', phase_started_at = now(),
         phase_deadline = now() + public.game_ms(public.setting_int('timer.intro_ms'))
   where id = room;
  -- Random first side, then the order goes round.
  update public.rooms
     set board_order = array(select x from unnest(board_order) x order by random())
   where id = room;
end;
$$;
revoke execute on function public.game_board_start(uuid) from public, anon, authenticated;

drop function public.game_board_take(uuid, uuid, int);
create function public.game_board_take(room uuid, category uuid, lvl int, wanted_slot int default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  cell public.room_board;
  fmt text;
  adds text[];
  need_media boolean;
  q uuid;
begin
  select * into r from public.rooms where id = room;
  loop
    if category is null then
      select * into cell from public.room_board where room_id = room and state = 'open' order by random() limit 1;
    else
      select * into cell from public.room_board
       where room_id = room and category_id = category and level = lvl and state = 'open'
         and (wanted_slot is null or slot = wanted_slot)
       order by slot limit 1;
    end if;
    if cell.room_id is null then
      perform public.game_finish(room);
      return;
    end if;

    select f.key into fmt
      from public.mode_components c
      join public.question_formats f on f.key = c.component_key and f.enabled
     where c.mode_id = r.mode_id and c.component_kind = 'format' and c.enabled and c.draw_weight > 0
       and exists (select 1 from public.game_board_pool(room, cell.category_id, cell.level, f.key, false))
     order by -ln(1 - random()) / c.draw_weight
     limit 1;
    exit when fmt is not null;
    -- Ran out since the board was built: the cell goes empty; try another.
    update public.room_board set state = 'empty'
     where room_id = room and category_id = cell.category_id and level = cell.level and slot = cell.slot;
    category := null;
    cell := null;
  end loop;

  adds := array(
    select a.key from public.mode_components c
      join public.rule_addons a on a.key = c.component_key and a.enabled
     where c.mode_id = r.mode_id and c.component_kind = 'addon' and c.enabled
       and coalesce((select rc.allowed from public.rule_compatibility rc
                      where rc.format_key = fmt and rc.component_kind = 'addon' and rc.component_key = a.key), true)
       and random() < a.draw_chance
     order by a.sort);
  need_media := exists (select 1 from public.rule_addons a
                         where a.key = any (adds) and coalesce((a.params ->> 'requires_media')::boolean, false));
  select id into q from public.game_board_pool(room, cell.category_id, cell.level, fmt, need_media) as id
   order by random() limit 1;
  if q is null then
    adds := array(select a from unnest(adds) a
                   where not exists (select 1 from public.rule_addons x
                                      where x.key = a and coalesce((x.params ->> 'requires_media')::boolean, false)));
    select id into q from public.game_board_pool(room, cell.category_id, cell.level, fmt, false) as id
     order by random() limit 1;
  end if;

  update public.room_board set state = 'used', round = r.round
   where room_id = room and category_id = cell.category_id and level = cell.level and slot = cell.slot;
  update public.room_rounds
     set category_id = cell.category_id, question_id = q, format_key = fmt, scoring_key = 'correct',
         addons = adds, options = public.game_shuffled_options(q, fmt),
         board_level = cell.level, board_points = cell.points
   where room_id = room and round = r.round;
  perform public.game_count_question(q, 1, 0, 0);
  update public.room_players set phase_ready = null where room_id = room and phase_ready is not null;
  perform public.game_set_phase(room, 'rule', public.game_rule_ms(room));
end;
$$;
revoke execute on function public.game_board_take(uuid, uuid, int, int) from public, anon, authenticated;

drop function public.game_board_pick(uuid, uuid, int);
create function public.game_board_pick(room uuid, category uuid, level int, slot int default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms := public.game_require_player(room);
  rr public.room_rounds;
  my_team int;
begin
  if r.phase <> 'board' then perform public.room_error('wrong_phase'); end if;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  if public.game_side_of(room, uid) is distinct from rr.sides[1] then perform public.room_error('not_your_turn'); end if;
  if r.teams_enabled then
    select team into my_team from public.room_players where room_id = room and user_id = uid;
    if uid is distinct from public.game_team_leader(room, my_team) then
      perform public.room_error('leader_picks');
    end if;
  end if;
  if not exists (select 1 from public.room_board b
                  where b.room_id = room and b.category_id = category and b.level = game_board_pick.level
                    and b.state = 'open' and (game_board_pick.slot is null or b.slot = game_board_pick.slot)) then
    perform public.room_error('cell_taken');
  end if;
  perform public.game_board_take(room, category, game_board_pick.level, game_board_pick.slot);
end;
$$;
revoke execute on function public.game_board_pick(uuid, uuid, int, int) from public, anon;
grant execute on function public.game_board_pick(uuid, uuid, int, int) to authenticated;

-- The tile's colour: the side that scored on it.
create or replace function public.game_board_settle(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  scorer text;
begin
  select * into r from public.rooms where id = room;
  select case when r.teams_enabled then p.team::text else p.user_id::text end into scorer
    from public.room_answers a
    join public.room_players p on p.room_id = a.room_id and p.user_id = a.user_id
   where a.room_id = room and a.round = r.round and a.points > 0
   order by a.points desc
   limit 1;
  update public.room_board b set winner = scorer where b.room_id = room and b.round = r.round;
end;
$$;
revoke execute on function public.game_board_settle(uuid) from public, anon, authenticated;

create or replace function public.game_next(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  fmt text;
  leaders uuid[];
begin
  select * into r from public.rooms where id = room;
  select format_key into fmt from public.room_rounds where room_id = room and round = r.round;
  update public.room_players set phase_ready = null where room_id = room and phase_ready is not null;

  case r.phase
    when 'intro' then
      if public.game_is_board(room) then
        perform public.game_board_open(room);
      else
        perform public.game_begin_round(room, 1);
      end if;
    when 'board' then
      -- Nobody picked in time: a random open cell.
      perform public.game_board_take(room, null, null);
    when 'transition' then
      if r.round > 1 and (select rule_mode from public.game_modes where id = r.mode_id) = 'fixed' then
        -- A fixed rule is explained once, before the first question.
        perform public.game_open_question(room);
      else
        perform public.game_set_phase(room, 'rule', public.game_rule_ms(room));
      end if;
    when 'rule' then
      perform public.game_open_question(room);
    when 'question' then
      if public.game_turn_based(room) and public.game_next_turn(room) then
        null;  -- the same question passed to the next team
      elsif public.game_is_board(room) and public.game_board_transfer(room) then
        null;  -- wrong or too late: the question passes to the next side
      elsif fmt = 'bluff' then
        perform public.game_open_bluff_pick(room);
      else
        perform public.game_score_round(room);
        perform public.game_board_settle(room);
        perform public.game_set_phase(room, 'reveal', public.setting_int('timer.reveal_ms'));
      end if;
    when 'bluff_pick' then
      perform public.game_score_round(room);
        perform public.game_board_settle(room);
      perform public.game_set_phase(room, 'reveal', public.setting_int('timer.reveal_ms'));
    when 'reveal' then
      leaders := array(select s.user_id from public.game_standings(room) s where s.place = 1 and s.points > 0);
      perform public.game_set_phase(room, 'results', public.setting_int('timer.results_ms'));
      update public.rooms set leader_ids = leaders where id = room;
    when 'results' then
      if public.game_is_board(room) then
        perform public.game_board_open(room);
      else
        perform public.game_begin_round(room, r.round + 1);
      end if;
    else
      null;
  end case;
end;
$$;
revoke execute on function public.game_next(uuid) from public, anon, authenticated;

create or replace function public.game_board_lifeline_ok(r public.rooms, rr public.room_rounds, uid uuid, lkey text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select rr.board_level is null or coalesce(
        -- Who answers on this turn: the side that picked; in a team, its leader.
        (case when r.teams_enabled then uid = public.game_team_leader(r.id, rr.sides[1]::int)
              else uid::text = rr.sides[1] end)
    and (lkey <> 'freeze' or cardinality(rr.sides) > 1)
    and (lkey <> 'swap_question' or (
          exists (select 1 from public.game_board_pool(r.id, rr.category_id, rr.board_level, rr.format_key, false))
      and (select count(*) from public.game_board_pool(r.id, rr.category_id, rr.board_level, null, false))
        > (select count(*) from public.room_board b
            where b.room_id = r.id and b.category_id = rr.category_id
              and b.level = rr.board_level and b.state = 'open'))), false)
$$;
revoke execute on function public.game_board_lifeline_ok(public.rooms, public.room_rounds, uuid, text) from public, anon, authenticated;

create or replace function public.game_lifeline_ok(r public.rooms, rr public.room_rounds, uid uuid, lkey text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select r.lifelines
     and (r.lifeline_keys is null or lkey = any (r.lifeline_keys))
     and (r.lifeline_uses is null
          or (select count(*) from public.room_answers ra
               where ra.room_id = r.id and ra.user_id = uid and ra.lifeline is not null) < r.lifeline_uses)
     and exists (select 1 from public.mode_components c
                  where c.mode_id = r.mode_id and c.component_kind = 'lifeline' and c.component_key = lkey and c.enabled)
     and exists (select 1 from public.lifelines l
                  where l.key = lkey and l.enabled
                    and (not (l.params ? 'requires_any')
                         or rr.scoring_key in (select jsonb_array_elements_text(l.params -> 'requires_any'))
                         or rr.addons && array(select jsonb_array_elements_text(l.params -> 'requires_any')))
                    and l.uses_per_match > (select count(*) from public.room_answers ra
                                             where ra.room_id = r.id and ra.user_id = uid and ra.lifeline = lkey))
     and exists (select 1 from public.lifeline_formats lf where lf.lifeline_key = lkey and lf.format_key = rr.format_key)
     and not (lkey in ('swap_question', 'second_chance') and rr.format_key = 'bluff')
     -- Another question would not share this one's locked or rotating answers.
     and not (lkey = 'swap_question' and rr.format_key = 'top_ten'
              and (public.game_top_ten_locks(r.id) or public.game_turn_based(r.id)))
     and public.game_board_lifeline_ok(r, rr, uid, lkey)
$$;
revoke execute on function public.game_lifeline_ok(public.rooms, public.room_rounds, uuid, text) from public, anon, authenticated;

create or replace function public.game_use_lifeline(room uuid, lifeline text, target uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms := public.game_require_player(room);
  rr public.room_rounds;
  a public.room_answers;
  l public.lifelines;
  q uuid;
  need_media boolean;
  v_hint jsonb;
  v_removed text[] := '{}';
  my_team int;
begin
  if r.phase <> 'rule' then perform public.room_error('wrong_phase'); end if;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  if exists (select 1 from public.room_players p
              where p.room_id = room and p.user_id = uid and p.phase_ready = r.round || ':' || r.phase) then
    perform public.room_error('lifeline_locked');
  end if;
  select * into l from public.lifelines where key = lifeline;

  insert into public.room_answers (room_id, round, user_id, question_id)
  values (room, r.round, uid, rr.question_id) on conflict do nothing;
  select * into a from public.room_answers where room_id = room and round = r.round and user_id = uid for update;
  if a.lifeline is not null then perform public.room_error('lifeline_used'); end if;
  if not public.game_lifeline_ok(r, rr, uid, lifeline) then perform public.room_error('lifeline_unavailable'); end if;

  if l.affects_others then
    select team into my_team from public.room_players where room_id = room and user_id = uid;
    if target is null or target = uid or not exists (
         select 1 from public.room_players p where p.room_id = room and p.user_id = target and p.status = 'active'
            and (not r.teams_enabled or p.team is distinct from my_team)) then
      perform public.room_error('bad_target');
    end if;
  else
    target := null;
  end if;

  case lifeline
    when 'remove_two' then
      if rr.format_key = 'mcq' then
        v_removed := array(select (o ->> 'id') from jsonb_array_elements(rr.options) o
                          where not (select qa.is_correct from public.question_answers qa where qa.id = (o ->> 'id')::uuid)
                          order by random() limit coalesce((l.params ->> 'remove')::int, 2));
      end if;  -- bluff: applied when the fakes are shown
    when 'extra_time' then
      update public.room_answers set extra_ms = coalesce((l.params ->> 'seconds')::int, 0) * 1000
       where room_id = room and round = r.round and user_id = uid;
    when 'hint' then
      v_hint := case rr.format_key
        when 'typed' then (select jsonb_build_object('kind', 'first_letter', 'text', left(qa.text, 1))
                             from public.question_answers qa where qa.question_id = a.question_id and qa.is_correct
                             order by qa.position limit 1)
        when 'order' then (select jsonb_build_object('kind', 'item', 'id', qa.id, 'text', qa.text, 'position', qa.position)
                             from public.question_answers qa where qa.question_id = a.question_id
                             order by random() limit 1)
        when 'top_ten' then (select jsonb_build_object('kind', 'answer', 'text', qa.text, 'position', qa.position)
                               from public.question_answers qa where qa.question_id = a.question_id and qa.is_correct
                               order by random() limit 1)
      end;
    when 'swap_question' then
      need_media := exists (select 1 from public.rule_addons x
                             where x.key = any (rr.addons) and coalesce((x.params ->> 'requires_media')::boolean, false));
      if rr.board_level is not null then
        -- The board: another question of the same category and level only.
        select id into q from public.game_board_pool(room, rr.category_id, rr.board_level, rr.format_key, need_media) as id
         order by random() limit 1;
      else
        select id into q from public.game_question_pool(room, rr.category_id, rr.format_key, need_media) as id
         order by random() limit 1;
      end if;
      if q is null and rr.board_level is null then
        select id into q from public.game_question_pool(room, null, rr.format_key, need_media) as id
         order by random() limit 1;
      end if;
      if q is null then perform public.room_error('no_other_question'); end if;
      update public.room_answers set question_id = q, options = public.game_shuffled_options(q, rr.format_key)
       where room_id = room and round = r.round and user_id = uid;
      perform public.game_count_question(q, 1, 0, 0);
    else
      null;  -- double, second_chance, freeze: applied later
  end case;

  update public.room_answers
     set lifeline = game_use_lifeline.lifeline, lifeline_target = target, hint = v_hint,
         removed = v_removed
   where room_id = room and round = r.round and user_id = uid;
  return jsonb_build_object('result', 'used');
end;
$$;
revoke execute on function public.game_use_lifeline(uuid, text, uuid) from public, anon;

create or replace function public.game_state(room uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  rr public.room_rounds;
  me public.room_answers;
  q public.questions;
  med public.media;
  ready_key text;
  shown boolean;     -- the question is on screen (or is_over)
  is_over boolean;   -- the question is over: answers may be shown
  res jsonb;
  names jsonb;
  live boolean;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select * into me from public.room_answers where room_id = room and round = r.round and user_id = uid;
  ready_key := r.round || ':' || r.phase;
  shown := r.phase in ('question', 'bluff_pick', 'reveal', 'results');
  is_over := r.phase in ('reveal', 'results', 'finished') and rr.ended_at is not null;
  select coalesce(jsonb_object_agg(p.user_id, p.display_name), '{}') into names
    from public.room_players p where p.room_id = room;

  res := jsonb_build_object(
    'server_now', now(),
    'status', r.status,
    'phase', r.phase,
    'round', r.round,
    'total_rounds', r.total_rounds,
    'phase_started_at', r.phase_started_at,
    'phase_deadline', r.phase_deadline,
    'teams', r.teams_enabled,
    'i_am_ready', (select phase_ready = ready_key from public.room_players where room_id = room and user_id = uid),
    'transitions', case when r.phase = 'transition' then coalesce((
        select jsonb_agg(jsonb_build_object('key', t.key, 'text_key', t.text_key, 'duration_ms', t.duration_ms,
                                            'animation', t.animation, 'sound_key', t.sound_key) order by t.sort)
          from public.transition_screens t where t.key = any (public.game_transition_keys(r.round, r.total_rounds))),
        '[]'::jsonb) end,
    'players', coalesce((select jsonb_agg(jsonb_build_object(
        'user_id', p.user_id, 'name', p.display_name, 'avatar_id', p.avatar_id, 'team', p.team,
        'ready', p.phase_ready = ready_key,
        'answered', coalesce(a.finished or a.pick is not null, false),
        'lifeline', case when is_over then a.lifeline end) order by p.joined_at)
      from public.room_players p
      left join public.room_answers a on a.room_id = room and a.round = r.round and a.user_id = p.user_id
      where p.room_id = room and p.status = 'active'), '[]'::jsonb),
    'standings', coalesce((select jsonb_agg(jsonb_build_object(
        'user_id', s.user_id, 'team', s.team, 'points', s.points, 'correct', s.correct, 'place', s.place)
        order by s.place, names ->> s.user_id::text)
      from public.game_standings(room) s), '[]'::jsonb),
    'team_standings', case when r.teams_enabled then coalesce((select jsonb_agg(jsonb_build_object(
        'team', t.team, 'points', t.points, 'place', t.place) order by t.place, t.team)
      from public.game_team_standings(room) t), '[]'::jsonb) end,
    'leader_ids', to_jsonb(r.leader_ids)
  );

  if rr.room_id is not null and r.phase not in ('intro', 'transition', 'board') then
    res := res || jsonb_build_object('rule', jsonb_build_object(
      'format', (select jsonb_build_object('key', f.key, 'name', f.name, 'params', public.game_format_params(r.mode_id, f.key))
                   from public.question_formats f where f.key = rr.format_key),
      'scoring', (select jsonb_build_object('key', s.key, 'name', s.name)
                    from public.scoring_types s where s.key = rr.scoring_key),
      'addons', coalesce((select jsonb_agg(jsonb_build_object('key', x.key, 'name', x.name, 'params', x.params)
                                            order by x.sort)
                            from public.rule_addons x where x.key = any (rr.addons)), '[]'::jsonb),
      'team_attempts', case when public.game_turn_based(room) then public.game_team_attempts(room) end,
      'category', (select c.name from public.question_categories c where c.id = rr.category_id)));
  end if;

  if public.game_is_board(room) then
    res := res || jsonb_build_object('board', jsonb_build_object(
      'categories', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by b.col)
                                from (select distinct category_id, col from public.room_board where room_id = room) b
                                join public.question_categories c on c.id = b.category_id), '[]'::jsonb),
      'levels', coalesce((select jsonb_agg(jsonb_build_object('level', x.level, 'points', x.points) order by x.level)
                            from (select distinct level, points from public.room_board where room_id = room) x), '[]'::jsonb),
      'per_level', coalesce((select max(b.slot) from public.room_board b where b.room_id = room), 1),
      'cells', coalesce((select jsonb_agg(jsonb_build_object(
                             'category_id', b.category_id, 'level', b.level, 'slot', b.slot,
                             'points', b.points, 'state', b.state, 'winner', b.winner,
                             'current', b.round is not null and b.round = r.round)
                           order by b.col, b.level, b.slot)
                           from public.room_board b where b.room_id = room), '[]'::jsonb)));
    if r.phase = 'board' and r.lifelines then
      -- The panel under the board: the lifelines this player has left.
      res := res || jsonb_build_object(
        'lifeline_uses_left', public.room_lifeline_uses_left(r, uid),
        'board_lifelines', coalesce((
          select jsonb_agg(jsonb_build_object(
              'key', l.key, 'name', l.name, 'description', l.description, 'needs_target', l.affects_others,
              'uses_left', greatest(0, l.uses_per_match - (select count(*) from public.room_answers ra
                                                            where ra.room_id = room and ra.user_id = uid
                                                              and ra.lifeline = l.key)))
              order by l.sort)
            from public.lifelines l
            join public.mode_components c on c.component_key = l.key and c.component_kind = 'lifeline'
                                         and c.mode_id = r.mode_id and c.enabled
           where l.enabled and (r.lifeline_keys is null or l.key = any (r.lifeline_keys))), '[]'::jsonb));
    end if;
    if rr.room_id is not null and cardinality(rr.sides) > 0 and r.phase <> 'finished' then
      res := res || jsonb_build_object('side', jsonb_build_object(
        'key', rr.sides[greatest(rr.turn, 1)],
        'team', case when r.teams_enabled then rr.sides[greatest(rr.turn, 1)]::int end,
        'user_id', case when not r.teams_enabled then rr.sides[greatest(rr.turn, 1)] end,
        'name', case when not r.teams_enabled then names ->> rr.sides[greatest(rr.turn, 1)] end,
        'leader_id', case when r.teams_enabled then public.game_team_leader(room, rr.sides[greatest(rr.turn, 1)]::int) end,
        'leader_name', case when r.teams_enabled
                         then names ->> public.game_team_leader(room, rr.sides[greatest(rr.turn, 1)]::int)::text end,
        'transfer', rr.turn > 1,
        'points', rr.board_points,
        'level', rr.board_level));
    end if;
  end if;

  if r.phase = 'rule' then
    res := res || jsonb_build_object(
      'lifelines', coalesce((select jsonb_agg(jsonb_build_object(
          'key', l.key, 'name', l.name, 'description', l.description, 'icon_path', l.icon_path,
          'needs_target', l.affects_others,
          'uses_left', l.uses_per_match - (select count(*) from public.room_answers ra
                                            where ra.room_id = room and ra.user_id = uid and ra.lifeline = l.key))
          order by l.sort)
        from public.lifelines l where public.game_lifeline_ok(r, rr, uid, l.key)), '[]'::jsonb),
      'my_lifeline', me.lifeline,
      'lifeline_uses_left', public.room_lifeline_uses_left(r, uid),
      -- The room's other lifelines: shown dimmed, they do not suit this round.
      'lifelines_off', case when r.lifelines then coalesce((
        select jsonb_agg(jsonb_build_object('key', l.key, 'name', l.name, 'description', l.description, 'uses_left', 0)
                         order by l.sort)
          from public.lifelines l
          join public.mode_components c on c.component_key = l.key and c.component_kind = 'lifeline'
                                       and c.mode_id = r.mode_id and c.enabled
         where l.enabled and (r.lifeline_keys is null or l.key = any (r.lifeline_keys))
           and not public.game_lifeline_ok(r, rr, uid, l.key)), '[]'::jsonb) else '[]'::jsonb end,
      'lifeline_opens_at', r.phase_started_at + public.game_ms(
          coalesce((select duration_ms from public.transition_screens where key = 'rule_draw' and enabled), 0)
          + public.setting_int('timer.rule_card_ms')));
  end if;

  if shown then
    select * into q from public.questions where id = coalesce(me.question_id, rr.question_id);
    select * into med from public.media where id = q.media_id;
    res := res || jsonb_build_object('question', jsonb_build_object(
      'prompt', q.prompt,
      'media', case when med.id is not null then jsonb_build_object(
                 'kind', med.kind, 'path', med.file_path, 'emoji', med.emoji_text, 'duration_ms', med.duration_ms) end,
      'memory', 'memory' = any (rr.addons),
      'opens_at', rr.opens_at,
      'deadline', rr.deadline + public.game_ms(coalesce(me.extra_ms, 0)),
      'pick_deadline', rr.pick_deadline,
      -- Removed choices («حذف إجابتين») stay in the list, flagged, so the
      -- app can show them struck through; the answer check refuses them.
      'options', (select coalesce(jsonb_agg(case when (o ->> 'id') = any (coalesce(me.removed, '{}'))
                                                 then o || '{"removed": true}'::jsonb else o end), '[]'::jsonb)
                    from jsonb_array_elements(coalesce(me.options, rr.options)) o),
      'answer_count', (select count(*) from public.question_answers qa where qa.question_id = q.id and qa.is_correct)));

    res := res || jsonb_build_object('me', jsonb_build_object(
      'finished', coalesce(me.finished, false),
      'correct', coalesce(me.correct, false),
      'attempts', coalesce(me.attempts, 0),
      'wrong', coalesce(me.wrong, 0),
      'retry_available', me.lifeline = 'second_chance' and not me.retry_used,
      'choice', me.choice,
      'removed', case when rr.format_key = 'bluff'
        then to_jsonb(array(select public.game_pick_key(rr.pick_salt, x) from unnest(me.removed) x))
        else to_jsonb(coalesce(me.removed, '{}')) end,
      'last_input', me.last_input,
      'found', coalesce((select jsonb_agg(jsonb_build_object('position', qa.position, 'text', qa.text) order by qa.position)
                           from public.question_answers qa where qa.question_id = me.question_id
                            and qa.position = any (me.found) and qa.is_correct), '[]'::jsonb),
      'order', to_jsonb(me.order_ids),
      'in_place', me.in_place,
      'fake', me.fake,
      'wrote_correct', coalesce(me.wrote_correct, false),
      'pick', public.game_pick_key(rr.pick_salt, me.pick),
      'lifeline', me.lifeline,
      'lifeline_target', me.lifeline_target,
      'hint', me.hint,
      'extra_ms', coalesce(me.extra_ms, 0),
      'frozen_until', me.frozen_until,
      'points', case when is_over then me.points end));

    -- Top ten with locks: each answer belongs to its first finder, shown to
    -- everyone at once (or only as taken while the live reveal is off).
    if rr.format_key = 'top_ten' and public.game_top_ten_locks(room) then
      live := coalesce((public.game_format_params(r.mode_id, 'top_ten') ->> 'live_reveal')::boolean, true);
      res := res || jsonb_build_object('locked', coalesce((
        select jsonb_agg(jsonb_build_object('position', qa.position,
                                            'text', case when live or is_over or a.user_id = uid then qa.text end,
                                            'user_id', a.user_id, 'name', names ->> a.user_id::text,
                                            'team', (select tp.team from public.room_players tp
                                                      where tp.room_id = room and tp.user_id = a.user_id))
                         order by qa.position)
          from public.room_answers a
          cross join unnest(a.found) p
          join public.question_answers qa on qa.question_id = a.question_id and qa.position = p and qa.is_correct
         where a.room_id = room and a.round = r.round), '[]'::jsonb));
    end if;

    if public.game_turn_based(room) and cardinality(rr.team_order) > 0 then
      res := res || jsonb_build_object('turn', jsonb_build_object(
        'team', rr.team_order[rr.turn],
        'index', rr.turn,
        'count', cardinality(rr.team_order),
        'attempts', public.game_team_attempts(room),
        'attempts_left', greatest(0, public.game_team_attempts(room)
                                     - public.game_team_used(room, rr.team_order[rr.turn]))));
    end if;

    if r.phase = 'bluff_pick' or is_over and rr.format_key = 'bluff' then
      res := res || jsonb_build_object('pick_options', coalesce((
        -- Every answer is listed: the player's own fake and the removed ones
        -- are flagged (game_answer refuses both). Keys are opaque.
        select jsonb_agg(jsonb_build_object(
            'key', public.game_pick_key(rr.pick_salt, o ->> 'key'), 'text', o ->> 'text',
            'mine', (o -> 'authors') ? uid::text,
            'removed', (o ->> 'key') = any (coalesce(me.removed, '{}'))))
          from jsonb_array_elements(rr.pick_options) o), '[]'::jsonb));
    end if;
  end if;

  if is_over then
    res := res || jsonb_build_object('reveal', jsonb_build_object(
      'answers', coalesce((select jsonb_agg(jsonb_build_object('id', qa.id, 'position', qa.position, 'text', qa.text,
                                                               'correct', qa.is_correct) order by qa.position)
                             from public.question_answers qa where qa.question_id = coalesce(me.question_id, rr.question_id)), '[]'::jsonb),
      'bluff', case when rr.format_key = 'bluff' then (
          select jsonb_agg(jsonb_build_object(
              'key', public.game_pick_key(rr.pick_salt, o ->> 'key'),
              'text', o ->> 'text', 'correct', (o ->> 'correct')::boolean,
              'author_ids', o -> 'authors',
              'picker_ids', (select coalesce(jsonb_agg(a.user_id), '[]'::jsonb)
                               from public.room_answers a
                              where a.room_id = room and a.round = r.round and a.pick = o ->> 'key'),
              'authors', (select coalesce(jsonb_agg(names ->> x), '[]'::jsonb) from jsonb_array_elements_text(o -> 'authors') x),
              'pickers', (select coalesce(jsonb_agg(names ->> a.user_id::text), '[]'::jsonb)
                            from public.room_answers a
                           where a.room_id = room and a.round = r.round and a.pick = o ->> 'key')))
            from jsonb_array_elements(rr.pick_options) o) end,
      'players', coalesce((select jsonb_agg(jsonb_build_object(
          'user_id', a.user_id, 'name', names ->> a.user_id::text, 'points', a.points,
          'correct', coalesce(a.correct or cardinality(a.found) > 0 or a.pick = 'c', false),
          'choice', a.choice,
          'choice_text', (select qa.text from public.question_answers qa where qa.id = a.choice),
          'text', coalesce(a.last_input, a.fake),
          'found', to_jsonb(a.found), 'in_place', a.in_place, 'lifeline', a.lifeline,
          'lifeline_name', (select l.name from public.lifelines l where l.key = a.lifeline),
          'swapped', a.question_id is distinct from rr.question_id)
          order by a.points desc, names ->> a.user_id::text)
        from public.room_answers a where a.room_id = room and a.round = r.round), '[]'::jsonb)));
  end if;

  if r.phase = 'finished' then
    res := res || jsonb_build_object('winner_ids', to_jsonb(r.leader_ids));
  end if;
  return res;
end;
$$;
revoke execute on function public.game_state(uuid) from public, anon;
