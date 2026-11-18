-- Step 21 (category board).
-- The board: one column per category, one row per level (the level is the
-- question's difficulty and sets the cell's points). The side on turn
-- (player, or the team's leader) picks a cell; a random one is taken if the
-- pick time runs out. Only that side answers (in a team, the first final
-- answer of any member). A wrong answer or no answer passes the question
-- once (board_transfers) to the next side for the full value, no penalty.
-- Points: the cell's value; order earns its share of items in place; top
-- ten is never split: any correct answer earns the full value.
-- The draw excludes bluff, speed and first-correct (one side answers alone).

alter table public.rooms drop constraint if exists rooms_phase_check;
alter table public.rooms add constraint rooms_phase_check check (phase in (
  'intro', 'transition', 'board', 'rule', 'question', 'bluff_pick', 'reveal', 'results', 'finished'));
alter table public.rooms
  add column board_order text[] not null default '{}',
  add column board_turn int not null default 0;
alter table public.room_rounds
  add column board_level int,
  add column board_points int,
  add column sides text[] not null default '{}';

create table public.room_board (
  room_id     uuid not null references public.rooms (id) on delete cascade,
  category_id uuid not null references public.question_categories (id) on delete cascade,
  level       int not null,
  points      int not null,
  col         int not null,
  state       text not null check (state in ('open', 'used', 'empty')),
  round       int,
  primary key (room_id, category_id, level)
);
alter table public.room_board enable row level security;
create policy room_board_select on public.room_board for select to authenticated
  using (public.has_permission('rooms.moderate'));
create trigger room_signal after insert or update or delete on public.room_board
  for each row execute function public.room_signal();

update public.game_modes
   set params = params || '{"board_transfers": 1, "top_ten_attempts": 1}'::jsonb
 where key = 'board';
-- One side answers alone: no bluff, speed or first-correct on the board.
update public.mode_components set enabled = false
 where mode_id = (select id from public.game_modes where key = 'board')
   and ((component_kind = 'format' and component_key = 'bluff')
     or (component_kind = 'scoring' and component_key = 'speed')
     or (component_kind = 'addon' and component_key = 'first_correct'));

create or replace function public.game_is_board(room uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select m.delivery = 'board_turns' from public.rooms r
                    join public.game_modes m on m.id = r.mode_id where r.id = room), false)
$$;
revoke execute on function public.game_is_board(uuid) from public, anon, authenticated;

-- A player's side: their team number in team mode, else their own id.
create or replace function public.game_side_of(room uuid, uid uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when r.teams_enabled then p.team::text else p.user_id::text end
    from public.rooms r
    join public.room_players p on p.room_id = r.id and p.user_id = uid and p.status = 'active'
   where r.id = room
$$;
revoke execute on function public.game_side_of(uuid, uuid) from public, anon, authenticated;

create or replace function public.game_side_active(room uuid, side text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.room_players p
                  where p.room_id = room and p.status = 'active'
                    and public.game_side_of(room, p.user_id) = side)
$$;
revoke execute on function public.game_side_active(uuid, text) from public, anon, authenticated;

-- Questions of a category at one level.
create or replace function public.game_board_pool(room uuid, category uuid, lvl int, fmt text, need_media boolean)
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select p.id from public.game_question_pool(room, category, fmt, need_media) as p(id)
    join public.questions q on q.id = p.id and q.level = lvl
$$;
revoke execute on function public.game_board_pool(uuid, uuid, int, text, boolean) from public, anon, authenticated;

-- Builds the board: picked categories first (in pick order), the rest at
-- random from the creator's groups; levels up to the host's tier limit.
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
                 where k.room_id = room group by k.category_id order by min(k.created_at));
  cats := cats[1:cnt];
  cats := cats || array(
    select qc.id from public.question_categories qc
     where qc.group_id = any (r.group_ids) and qc.enabled and not (qc.id = any (cats))
       and (r.host_id is null or public.can_pick_category(r.host_id, qc.id))
       and exists (select 1 from public.game_question_pool(room, qc.id, null, false))
     order by random()
     limit greatest(cnt - coalesce(array_length(cats, 1), 0), 0));

  delete from public.room_board where room_id = room;
  insert into public.room_board (room_id, category_id, level, points, col, state)
  select room, c.cat, bl.level, bl.points, c.ord::int,
         case when exists (select 1 from public.game_board_pool(room, c.cat, bl.level, null, false))
              then 'open' else 'empty' end
    from unnest(cats) with ordinality as c(cat, ord)
    cross join (select level, points from public.board_levels
                 where mode_id = r.mode_id order by level limit lv) bl;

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

-- Next turn: the next side (still in the room) picks; the following sides
-- receive the question if it is passed on.
create or replace function public.game_board_open(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  live text[];
  n int;
  t int;
  transfers int;
  sides text[];
begin
  select * into r from public.rooms where id = room;
  live := array(select x from unnest(r.board_order) with ordinality as o(x, i)
                 where public.game_side_active(room, x) order by i);
  n := coalesce(array_length(live, 1), 0);
  if n = 0 or not exists (select 1 from public.room_board where room_id = room and state = 'open') then
    perform public.game_finish(room);
    return;
  end if;
  t := r.board_turn;  -- turns taken so far
  transfers := least(n - 1, coalesce((select (params ->> 'board_transfers')::int from public.game_modes
                                       where id = r.mode_id), 1));
  sides := array(select live[1 + ((t + i) % n)] from generate_series(0, transfers) i);

  update public.rooms set round = round + 1, board_turn = board_turn + 1 where id = room;
  insert into public.room_rounds (room_id, round, sides, turn)
  values (room, r.round + 1, sides, 1);
  perform public.game_set_phase(room, 'board', public.setting_int('timer.board_pick_ms'));
end;
$$;
revoke execute on function public.game_board_open(uuid) from public, anon, authenticated;

-- Takes a cell (a random open one when category is null): draws the format
-- and a question of that category and level, then shows the rule card.
create or replace function public.game_board_take(room uuid, category uuid, lvl int)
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
       where room_id = room and category_id = category and level = lvl and state = 'open';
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
     where room_id = room and category_id = cell.category_id and level = cell.level;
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
   where room_id = room and category_id = cell.category_id and level = cell.level;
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
revoke execute on function public.game_board_take(uuid, uuid, int) from public, anon, authenticated;

-- Wrong or too late: the question goes to the next side, once per transfer.
create or replace function public.game_board_transfer(room uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  rr public.room_rounds;
  ends timestamptz;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  if rr.turn >= cardinality(rr.sides) then return false; end if;
  if exists (select 1 from public.room_answers a
              where a.room_id = room and a.round = r.round
                and public.game_side_of(room, a.user_id) = rr.sides[rr.turn]
                and (a.correct or cardinality(a.found) > 0 or a.in_place > 0)) then
    return false;  -- the side scored: no transfer
  end if;
  ends := now() + public.game_ms(r.question_time_ms);
  update public.room_rounds set turn = turn + 1, opens_at = now(), deadline = ends
   where room_id = room and round = r.round;
  update public.rooms
     set phase_started_at = now(),
         phase_deadline = ends + public.game_ms(public.setting_int('timer.answer_grace_ms'))
   where id = room;
  return true;
end;
$$;
revoke execute on function public.game_board_transfer(uuid) from public, anon, authenticated;

-- The side on turn picks a cell (in a team: its leader, or its first member
-- when it has none).
create or replace function public.game_board_pick(room uuid, category uuid, level int)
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
    if uid <> coalesce(
         (select p.user_id from public.room_players p
           where p.room_id = room and p.team = my_team and p.status = 'active' and p.team_leader limit 1),
         (select p.user_id from public.room_players p
           where p.room_id = room and p.team = my_team and p.status = 'active' order by p.joined_at limit 1)) then
      perform public.room_error('leader_picks');
    end if;
  end if;
  if not exists (select 1 from public.room_board b
                  where b.room_id = room and b.category_id = category and b.level = game_board_pick.level
                    and b.state = 'open') then
    perform public.room_error('cell_taken');
  end if;
  perform public.game_board_take(room, category, game_board_pick.level);
end;
$$;
revoke execute on function public.game_board_pick(uuid, uuid, int) from public, anon;

insert into public.ui_texts (key, locale, value) values
  ('room.error.cell_taken', 'ar', 'هذه الخانة غير متاحة')
on conflict (key, locale) do nothing;

-- Every pick guarantees one question from its category (a category picked
-- twice counts twice); the remaining rounds go to other categories of the
-- creator's groups at random.
create or replace function public.game_start(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  m public.game_modes;
  total int;
  cats uuid[];
  extra uuid[];
  i int := 0;
begin
  select * into r from public.rooms where id = room for update;
  select * into m from public.game_modes where id = r.mode_id;
  if m.delivery = 'board_turns' then
    perform public.game_board_start(room);
    return;
  end if;

  total := greatest(1, coalesce(r.rounds, public.setting_int('room.rounds_default')));
  cats := array(select category_id from public.room_category_picks where room_id = room order by random());
  cats := cats[1:total];

  extra := array(
    select qc.id from public.question_categories qc
     where qc.group_id = any (r.group_ids) and qc.enabled
       and (r.host_id is null or public.can_pick_category(r.host_id, qc.id))
       and exists (select 1 from public.game_question_pool(room, qc.id, null, false))
     order by (qc.id = any (cats)), random());
  while coalesce(array_length(cats, 1), 0) < total loop
    if coalesce(array_length(extra, 1), 0) = 0 then
      cats := cats || null::uuid;  -- drawn from any category later
    else
      cats := cats || extra[1 + i % array_length(extra, 1)];
      i := i + 1;
    end if;
  end loop;

  delete from public.room_rounds where room_id = room;
  insert into public.room_rounds (room_id, round, category_id)
  select room, c.ord::int, c.cat from unnest(cats) with ordinality as c(cat, ord);

  update public.room_players set phase_ready = null where room_id = room;
  update public.rooms
     set total_rounds = total, round = 0, leader_ids = '{}',
         phase = 'intro', phase_started_at = now(),
         phase_deadline = now() + public.game_ms(public.setting_int('timer.intro_ms'))
   where id = room;
end;
$$;
revoke execute on function public.game_start(uuid) from public, anon, authenticated;

-- One step forward from the current phase.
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
        perform public.game_set_phase(room, 'reveal', public.setting_int('timer.reveal_ms'));
      end if;
    when 'bluff_pick' then
      perform public.game_score_round(room);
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

create or replace function public.game_everyone_done(room uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  rr public.room_rounds;
  key text;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  key := r.round || ':' || r.phase;

  if r.phase = 'question' then
    if 'first_correct' = any (rr.addons) and rr.format_key <> 'top_ten'
       and exists (select 1 from public.room_answers where room_id = room and round = r.round and correct) then
      return true;
    end if;
    if rr.format_key = 'top_ten' and public.game_top_ten_locks(room)
       and (select count(distinct p) from public.room_answers a, unnest(a.found) p
             where a.room_id = room and a.round = r.round)
           >= (select count(*) from public.question_answers where question_id = rr.question_id and is_correct) then
      return true;
    end if;
    if public.game_is_board(room) then
      -- Only the side on turn answers; it is done once one of its answers is final.
      return exists (select 1 from public.room_answers a
                      where a.room_id = room and a.round = r.round and a.finished
                        and public.game_side_of(room, a.user_id) = rr.sides[rr.turn]);
    end if;
    if public.game_turn_based(room) then
      -- The team on turn is done when its shared attempts are used up.
      return public.game_team_used(room, rr.team_order[rr.turn]) >= public.game_team_attempts(room);
    end if;
    return not exists (
      select 1 from public.room_players p
        left join public.room_answers a on a.room_id = room and a.round = r.round and a.user_id = p.user_id
       where p.room_id = room and p.status = 'active' and not coalesce(a.finished, false));
  elsif r.phase = 'bluff_pick' then
    return not exists (
      select 1 from public.room_players p
        left join public.room_answers a on a.room_id = room and a.round = r.round and a.user_id = p.user_id
       where p.room_id = room and p.status = 'active'
         and not coalesce(a.wrote_correct, false) and a.pick is null);
  elsif r.phase in ('intro', 'transition', 'rule', 'reveal', 'results') then
    return not exists (select 1 from public.room_players p
                        where p.room_id = room and p.status = 'active' and p.phase_ready is distinct from key);
  end if;
  return false;
end;
$$;
revoke execute on function public.game_everyone_done(uuid) from public, anon, authenticated;

-- answer: {choice: id} (choices) | {text} (typed, top ten, bluff fake)
--       | {order: [id, …]} (order) | {pick: key} (bluff, stage 2)
-- Returns {result, …}: correct | wrong | retry | repeat | locked | saved |
-- write_fake (bluff: you wrote the real answer, now write a fake).
create or replace function public.game_answer(room uuid, answer jsonb)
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
  fp jsonb;
  mt record;
  pos int;
  ids uuid[];
  correct_ids uuid[];
  result jsonb;
  total_answers int;
  own_deadline timestamptz;
  turn_based boolean;
  my_team int;
  locking boolean;
begin
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select * into a from public.room_answers where room_id = room and round = r.round and user_id = uid for update;
  if not found then perform public.room_error('wrong_phase'); end if;
  fp := public.game_format_params(r.mode_id, rr.format_key);

  -- Bluff, stage 2.
  if r.phase = 'bluff_pick' then
    if now() > rr.pick_deadline + public.game_ms(public.setting_int('timer.answer_grace_ms')) then
      perform public.room_error('too_late');
    end if;
    if a.wrote_correct then perform public.room_error('cannot_pick'); end if;
    if a.pick is not null then perform public.room_error('already_answered'); end if;
    if not exists (select 1 from jsonb_array_elements(rr.pick_options) o
                    where o ->> 'key' = answer ->> 'pick' and not (o ->> 'key') = any (a.removed)) then
      perform public.room_error('bad_answer');
    end if;
    if a.fake_norm is not null and answer ->> 'pick' = left(md5(a.fake_norm), 10) then
      perform public.room_error('own_fake');
    end if;
    update public.room_answers set pick = answer ->> 'pick', picked_at = now()
     where room_id = room and round = r.round and user_id = uid;
    perform public.game_try_advance(room);
    return jsonb_build_object('result', 'saved');
  end if;

  if r.phase <> 'question' then perform public.room_error('wrong_phase'); end if;
  own_deadline := rr.deadline + public.game_ms(a.extra_ms);
  if now() < rr.opens_at then perform public.room_error('not_open'); end if;
  if a.frozen_until is not null and now() < a.frozen_until then perform public.room_error('frozen'); end if;
  if now() > own_deadline + public.game_ms(public.setting_int('timer.answer_grace_ms')) then
    perform public.room_error('too_late');
  end if;
  if a.finished then perform public.room_error('already_answered'); end if;
  if public.game_is_board(room) then
    -- The board: only the side on turn answers; in a team the first final answer is the team's.
    if public.game_side_of(room, uid) is distinct from rr.sides[rr.turn] then
      perform public.room_error('not_your_turn');
    end if;
    if exists (select 1 from public.room_answers o
                where o.room_id = room and o.round = r.round and o.finished
                  and public.game_side_of(room, o.user_id) = rr.sides[rr.turn]) then
      perform public.room_error('already_answered');
    end if;
  end if;

  case rr.format_key
    when 'mcq' then
      if not exists (select 1 from jsonb_array_elements(coalesce(a.options, rr.options)) o
                      where o ->> 'id' = answer ->> 'choice')
         or (answer ->> 'choice') = any (a.removed) then
        perform public.room_error('bad_answer');
      end if;
      if (select is_correct from public.question_answers where id = (answer ->> 'choice')::uuid) then
        update public.room_answers set choice = (answer ->> 'choice')::uuid, correct = true, finished = true,
               answered_at = now(), attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'correct');
      elsif a.lifeline = 'second_chance' and not a.retry_used then
        update public.room_answers set retry_used = true, wrong = wrong + 1, attempts = attempts + 1,
               removed = removed || (answer ->> 'choice')
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'retry');
      else
        update public.room_answers set choice = (answer ->> 'choice')::uuid, finished = true,
               wrong = wrong + 1, attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'wrong');
      end if;

    when 'typed' then
      if length(btrim(coalesce(answer ->> 'text', ''))) = 0 then perform public.room_error('bad_answer'); end if;
      select * into mt from public.match_answer(a.question_id, answer ->> 'text');
      if coalesce(mt.matched, false) then
        update public.room_answers set last_input = answer ->> 'text', correct = true, finished = true,
               answered_at = now(), attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'correct', 'answer', mt.answer_text);
      elsif a.lifeline = 'second_chance' and not a.retry_used then
        update public.room_answers set last_input = answer ->> 'text', retry_used = true,
               wrong = wrong + 1, attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'retry');
      else
        update public.room_answers set last_input = answer ->> 'text', finished = true,
               wrong = wrong + 1, attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'wrong');
      end if;

    when 'top_ten' then
      if length(btrim(coalesce(answer ->> 'text', ''))) = 0 then perform public.room_error('bad_answer'); end if;
      locking := 'first_correct' = any (rr.addons) or coalesce((fp ->> 'lock')::boolean, false);
      turn_based := public.game_turn_based(room);
      if turn_based then
        -- Teams take turns; the team on turn shares its attempts.
        select team into my_team from public.room_players where room_id = room and user_id = uid;
        if my_team is distinct from rr.team_order[rr.turn] then perform public.room_error('not_your_turn'); end if;
        if public.game_team_used(room, my_team) >= public.game_team_attempts(room) then
          perform public.room_error('no_attempts');
        end if;
      end if;
      select count(*) into total_answers from public.question_answers where question_id = a.question_id and is_correct;
      select * into mt from public.match_answer(a.question_id, answer ->> 'text');
      pos := case when coalesce(mt.matched, false) then mt.answer_position end;
      if pos is not null and pos = any (a.found) then
        return jsonb_build_object('result', 'repeat', 'position', pos, 'answer', mt.answer_text);
      end if;
      if turn_based and pos is not null
         and exists (select 1 from public.room_answers o
                       join public.room_players op on op.room_id = o.room_id and op.user_id = o.user_id
                      where o.room_id = room and o.round = r.round and o.user_id <> uid
                        and op.team = my_team and pos = any (o.found)) then
        -- A teammate already found it: counted once; costs an attempt only if the dashboard says so.
        if coalesce((fp ->> 'team_duplicate_costs_attempt')::boolean, false) then
          update public.room_answers set attempts = attempts + 1, last_input = answer ->> 'text'
           where room_id = room and round = r.round and user_id = uid;
          perform public.game_try_advance(room);
        end if;
        return jsonb_build_object('result', 'repeat', 'position', pos, 'answer', mt.answer_text);
      end if;
      if pos is not null and locking
         and exists (select 1 from public.room_answers o
                      where o.room_id = room and o.round = r.round and o.user_id <> uid and pos = any (o.found)) then
        -- Locked by the first finder: no attempt lost.
        return jsonb_build_object('result', 'locked', 'position', pos, 'answer', mt.answer_text);
      end if;
      update public.room_answers ra
         set last_input = answer ->> 'text',
             attempts = ra.attempts + 1,
             wrong = ra.wrong + case when pos is null then 1 else 0 end,
             found = case when pos is null then ra.found else ra.found || pos end,
             correct = ra.correct or pos is not null,
             answered_at = case when pos is not null and ra.answered_at is null then now() else ra.answered_at end,
             finished = not turn_based
                        and (ra.attempts + 1 >= coalesce((fp ->> 'attempts')::int, 3)
                             or cardinality(ra.found) + case when pos is null then 0 else 1 end >= total_answers)
       where ra.room_id = room and ra.round = r.round and ra.user_id = uid;
      result := case when pos is null then jsonb_build_object('result', 'wrong')
                     else jsonb_build_object('result', 'correct', 'position', pos, 'answer', mt.answer_text) end;

    when 'order' then
      ids := array(select jsonb_array_elements_text(answer -> 'order')::uuid);
      if coalesce(array_length(ids, 1), 0) <> jsonb_array_length(coalesce(a.options, rr.options))
         or exists (select 1 from unnest(ids) i
                     where not exists (select 1 from jsonb_array_elements(coalesce(a.options, rr.options)) o
                                        where (o ->> 'id')::uuid = i))
         or (select count(distinct i) from unnest(ids) i) <> array_length(ids, 1) then
        perform public.room_error('bad_answer');
      end if;
      correct_ids := array(select id from public.question_answers where question_id = a.question_id order by position);
      update public.room_answers
         set order_ids = ids, finished = true, answered_at = now(), attempts = 1,
             in_place = (select count(*) from generate_subscripts(ids, 1) i where ids[i] = correct_ids[i]),
             correct = ids = correct_ids
       where room_id = room and round = r.round and user_id = uid
       returning jsonb_build_object('result', case when correct then 'correct' else 'saved' end,
                                    'in_place', in_place) into result;

    when 'bluff' then
      if length(btrim(coalesce(answer ->> 'text', ''))) = 0 then perform public.room_error('bad_answer'); end if;
      select * into mt from public.match_answer(a.question_id, answer ->> 'text');
      if coalesce(mt.matched, false) then
        if a.wrote_correct then perform public.room_error('too_close'); end if;
        update public.room_answers set wrote_correct = true, correct = true, answered_at = now(),
               attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'write_fake');
      else
        update public.room_answers
           set fake = btrim(answer ->> 'text'), fake_norm = public.normalize_ar(answer ->> 'text'),
               finished = true, attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'saved');
      end if;

    else
      perform public.room_error('bad_answer');
  end case;

  perform public.game_try_advance(room);
  return result;
end;
$$;
revoke execute on function public.game_answer(uuid, jsonb) from public, anon;

create or replace function public.game_score_round(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  rr public.room_rounds;
  m public.game_modes;
  fp jsonb;
  sp jsonb;
  speed boolean;
  first_on boolean;
  first_bonus int;
  mem_bonus int := 0;
  mult_formats text[];
  a record;
  base numeric;
  units int;
  pts numeric;
  fooled int;
  first_at timestamptz;
  items int;
  rank_points jsonb;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  if rr.ended_at is not null then return; end if;
  select * into m from public.game_modes where id = r.mode_id;
  fp := public.game_format_params(r.mode_id, rr.format_key);
  select params into sp from public.scoring_types where key = 'speed';
  speed := rr.scoring_key = 'speed';
  first_on := 'first_correct' = any (rr.addons);
  select coalesce((params ->> 'bonus')::int, 0) into first_bonus from public.rule_addons where key = 'first_correct';
  if 'memory' = any (rr.addons) then
    select coalesce((params ->> 'bonus_per_correct')::int, 0) into mem_bonus from public.rule_addons where key = 'memory';
  end if;
  mult_formats := array(select jsonb_array_elements_text(coalesce(sp -> 'multiplier_formats', '[]')));
  rank_points := case when r.teams_enabled and fp ? 'team_rank_points' then fp -> 'team_rank_points'
                      else coalesce(fp -> 'rank_points', '[]') end;

  select min(answered_at) into first_at from public.room_answers
   where room_id = room and round = r.round and correct;

  for a in
    select x.*, rank() over (partition by x.qualifies order by x.t) as spd
    from (
      select ra.*,
             case rr.format_key
               when 'top_ten' then cardinality(ra.found) > 0
               when 'order' then ra.in_place > 0
               when 'bluff' then ra.pick = 'c'
               else ra.correct
             end as qualifies,
             coalesce(case when rr.format_key = 'bluff' then ra.picked_at else ra.answered_at end, 'infinity') as t
      from public.room_answers ra
      where ra.room_id = room and ra.round = r.round
    ) x
  loop
    base := 0; units := 0; fooled := 0;
    case rr.format_key
      when 'top_ten' then
        select coalesce(sum((rank_points ->> (p - 1))::numeric), 0), count(*) into base, units
          from unnest(a.found) p;
      when 'order' then
        items := jsonb_array_length(coalesce(a.options, rr.options));
        base := a.in_place * coalesce((fp ->> 'points_per_item')::int, 0)
              + case when items > 0 and a.in_place = items then coalesce((fp ->> 'full_order_bonus')::int, 0) else 0 end;
        units := a.in_place;
      when 'bluff' then
        if a.pick = 'c' then base := coalesce((fp ->> 'pick_correct_points')::int, 0); units := 1; end if;
        if a.fake_norm is not null then
          select count(*) into fooled from public.room_answers o
           where o.room_id = room and o.round = r.round and o.user_id <> a.user_id
             and o.pick = left(md5(a.fake_norm), 10);
        end if;
      else
        if a.correct then base := coalesce((fp ->> 'points')::int, 0); units := 1; end if;
    end case;

    if rr.board_points is not null then
      -- The board: the cell's value. Order earns its share of items in place;
      -- every other format earns the full value or nothing.
      items := jsonb_array_length(coalesce(a.options, rr.options));
      base := case
        when rr.format_key = 'order' then round(rr.board_points * a.in_place::numeric / greatest(items, 1))
        when a.qualifies then rr.board_points
        else 0 end;
    end if;

    if first_on and rr.format_key <> 'top_ten' then
      -- First correct answer only, plus the bonus; the scoring type is ignored.
      pts := case when a.correct and a.answered_at = first_at then base + first_bonus else 0 end;
      units := case when pts > 0 then units else 0 end;
    elsif speed and not first_on and a.qualifies then
      if rr.format_key = any (mult_formats) then
        pts := base * coalesce((sp -> 'multipliers' ->> (least(a.spd, jsonb_array_length(sp -> 'multipliers')) - 1)::int)::numeric, 1);
      else
        pts := coalesce((sp -> 'points' ->> (least(a.spd, jsonb_array_length(sp -> 'points')) - 1)::int)::numeric, base);
      end if;
    else
      pts := base;
    end if;

    if rr.format_key = 'bluff' then
      pts := pts + fooled * coalesce((fp ->> 'fooled_points_each')::int, 0)
                 + case when a.wrote_correct then coalesce((fp ->> 'wrote_correct_points')::int, 0) else 0 end;
    end if;
    pts := pts + mem_bonus * units;
    if a.lifeline = 'double' then
      pts := pts * coalesce((select (params ->> 'multiplier')::numeric from public.lifelines where key = 'double'), 2);
    end if;

    update public.room_answers set points = round(pts)::int, scored = true
     where room_id = room and round = r.round and user_id = a.user_id;

    -- Statistics.
    if a.attempts > 0 or a.choice is not null or a.order_ids is not null or a.fake is not null or a.pick is not null then
      perform public.game_count_question(a.question_id, 0, 1, case when a.qualifies then 1 else 0 end);
      update public.player_stats
         set answers_total = answers_total + 1,
             answers_correct = answers_correct + case when a.qualifies then 1 else 0 end,
             updated_at = now()
       where user_id = a.user_id;
      if rr.category_id is not null then
        insert into public.player_stats_breakdown (user_id, mode_id, category_id, answers_total, answers_correct)
        values (a.user_id, m.id, rr.category_id, 1, case when a.qualifies then 1 else 0 end)
        on conflict (user_id, mode_id, category_id) do update
          set answers_total = public.player_stats_breakdown.answers_total + 1,
              answers_correct = public.player_stats_breakdown.answers_correct + excluded.answers_correct;
      end if;
    end if;
  end loop;

  update public.room_rounds set ended_at = now() where room_id = room and round = r.round;
end;
$$;
revoke execute on function public.game_score_round(uuid) from public, anon, authenticated;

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
      'category', (select c.name from public.question_categories c where c.id = rr.category_id)));
  end if;

  if public.game_is_board(room) then
    res := res || jsonb_build_object('board', jsonb_build_object(
      'categories', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by b.col)
                                from (select distinct category_id, col from public.room_board where room_id = room) b
                                join public.question_categories c on c.id = b.category_id), '[]'::jsonb),
      'levels', coalesce((select jsonb_agg(jsonb_build_object('level', x.level, 'points', x.points) order by x.level)
                            from (select distinct level, points from public.room_board where room_id = room) x), '[]'::jsonb),
      'cells', coalesce((select jsonb_agg(jsonb_build_object('category_id', b.category_id, 'level', b.level,
                                                             'points', b.points, 'state', b.state))
                           from public.room_board b where b.room_id = room), '[]'::jsonb)));
    if rr.room_id is not null and cardinality(rr.sides) > 0 and r.phase <> 'finished' then
      res := res || jsonb_build_object('side', jsonb_build_object(
        'key', rr.sides[greatest(rr.turn, 1)],
        'team', case when r.teams_enabled then rr.sides[greatest(rr.turn, 1)]::int end,
        'user_id', case when not r.teams_enabled then rr.sides[greatest(rr.turn, 1)] end,
        'name', case when not r.teams_enabled then names ->> rr.sides[greatest(rr.turn, 1)] end,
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
      'options', (select coalesce(jsonb_agg(o), '[]'::jsonb)
                    from jsonb_array_elements(coalesce(me.options, rr.options)) o
                   where not (o ->> 'id') = any (coalesce(me.removed, '{}'))),
      'answer_count', (select count(*) from public.question_answers qa where qa.question_id = q.id and qa.is_correct)));

    res := res || jsonb_build_object('me', jsonb_build_object(
      'finished', coalesce(me.finished, false),
      'correct', coalesce(me.correct, false),
      'attempts', coalesce(me.attempts, 0),
      'wrong', coalesce(me.wrong, 0),
      'retry_available', me.lifeline = 'second_chance' and not me.retry_used,
      'choice', me.choice,
      'removed', to_jsonb(coalesce(me.removed, '{}')),
      'last_input', me.last_input,
      'found', coalesce((select jsonb_agg(jsonb_build_object('position', qa.position, 'text', qa.text) order by qa.position)
                           from public.question_answers qa where qa.question_id = me.question_id
                            and qa.position = any (me.found) and qa.is_correct), '[]'::jsonb),
      'order', to_jsonb(me.order_ids),
      'in_place', me.in_place,
      'fake', me.fake,
      'wrote_correct', coalesce(me.wrote_correct, false),
      'pick', me.pick,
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
        select jsonb_agg(jsonb_build_object('key', o ->> 'key', 'text', o ->> 'text', 'mine',
                                            (o -> 'authors') ? uid::text))
          from jsonb_array_elements(rr.pick_options) o
         where not (o ->> 'key') = any (coalesce(me.removed, '{}'))
           and not (r.phase = 'bluff_pick' and (o -> 'authors') ? uid::text)), '[]'::jsonb));
    end if;
  end if;

  if is_over then
    res := res || jsonb_build_object('reveal', jsonb_build_object(
      'answers', coalesce((select jsonb_agg(jsonb_build_object('id', qa.id, 'position', qa.position, 'text', qa.text,
                                                               'correct', qa.is_correct) order by qa.position)
                             from public.question_answers qa where qa.question_id = rr.question_id), '[]'::jsonb),
      'bluff', case when rr.format_key = 'bluff' then (
          select jsonb_agg(jsonb_build_object(
              'key', o ->> 'key', 'text', o ->> 'text', 'correct', (o ->> 'correct')::boolean,
              'authors', (select coalesce(jsonb_agg(names ->> x), '[]'::jsonb) from jsonb_array_elements_text(o -> 'authors') x),
              'pickers', (select coalesce(jsonb_agg(names ->> a.user_id::text), '[]'::jsonb)
                            from public.room_answers a
                           where a.room_id = room and a.round = r.round and a.pick = o ->> 'key')))
            from jsonb_array_elements(rr.pick_options) o) end,
      'players', coalesce((select jsonb_agg(jsonb_build_object(
          'user_id', a.user_id, 'name', names ->> a.user_id::text, 'points', a.points,
          'correct', coalesce(a.correct or cardinality(a.found) > 0 or a.pick = 'c', false),
          'choice', a.choice, 'text', coalesce(a.last_input, a.fake),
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
