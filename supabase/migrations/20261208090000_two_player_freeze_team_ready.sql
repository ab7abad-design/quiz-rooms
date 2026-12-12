-- Owner's fixes (2026-12-12), from the two-player game of 2026-12-11.
--
-- 1. Freeze with two players. When a phase's time ran out, both phones (and
--    rooms_tick) called game_try_advance, which waits for the room row lock.
--    The calls queued, each holding a pooled connection, until everything in
--    the project stalled (requests up to 94 s). Also the write paths took
--    their locks in different orders (answer row, then room; room, then
--    answers in game_next), which deadlocked.
--    * game_advance (the phones' nudge) and rooms_tick now skip a room that
--      someone else is already moving on: game_try_advance_nowait.
--    * game_require_player, used by every game write (answer, lifeline,
--      ready, board pick), locks the room row first, so all of them take
--      locks in the same order as game_next. This also stops a board pick
--      racing the random pick when the time runs out.
-- 2. Teams: on screens with «جاهز» only the team leaders' presses count
--    (game_ready_voter); game_state marks them as 'votes'.

create or replace function public.game_require_player(room uuid)
returns public.rooms
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  -- The room row first: every game write then locks in the same order.
  select * into r from public.rooms where id = room for update;
  if r.status <> 'playing' then perform public.room_error('not_playing'); end if;
  return r;
end;
$$;

-- Moves the room on unless someone else holds it right now (they are moving
-- it, or a player's write is in progress; the next nudge tries again).
create or replace function public.game_try_advance_nowait(room uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform 1 from public.rooms where id = room for update skip locked;
  if not found then return false; end if;
  return public.game_try_advance(room);
end;
$$;
revoke execute on function public.game_try_advance_nowait(uuid) from public, anon, authenticated;

create or replace function public.game_advance(room uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  return public.game_try_advance_nowait(room);
end;
$$;

create or replace function public.rooms_tick()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  absent record;
  due record;
begin
  for absent in select room_id, user_id from public.room_players
                 where status = 'active'
                   and last_seen_at < now() - make_interval(secs => public.setting_int('timer.absence_kick_ms') / 1000.0) loop
    update public.room_players set status = 'left', left_at = now(), is_ready = false, team_leader = false
     where room_id = absent.room_id and user_id = absent.user_id;
    perform public.room_after_leave(absent.room_id, absent.user_id);
  end loop;

  for due in select id from public.rooms
              where status = 'waiting' and ready_deadline is not null and ready_deadline <= now() loop
    perform public.room_try_start(due.id);
  end loop;

  for due in select id from public.rooms
              where status = 'playing' and phase_deadline is not null and phase_deadline <= now() loop
    perform public.game_try_advance_nowait(due.id);
  end loop;

  update public.rooms rm set status = 'closed', finished_at = now()
   where rm.status = 'waiting'
     and rm.created_at < now() - make_interval(secs => public.setting_int('room.empty_close_ms') / 1000.0)
     and not exists (select 1 from public.room_players pl where pl.room_id = rm.id and pl.status = 'active');
end;
$$;

-- Whose «جاهز» counts: everyone when solo; with teams, each team's leader.
create or replace function public.game_ready_voter(room uuid, uid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select not r.teams_enabled or p.team is null or public.game_team_leader(room, p.team) = uid
    from public.rooms r
    join public.room_players p on p.room_id = r.id and p.user_id = uid
   where r.id = room
$$;
revoke execute on function public.game_ready_voter(uuid, uuid) from public, anon, authenticated;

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
    -- With teams only the team leaders' «جاهز» counts.
    return not exists (select 1 from public.room_players p
                        where p.room_id = room and p.status = 'active' and p.phase_ready is distinct from key
                          and public.game_ready_voter(room, p.user_id));
  end if;
  return false;
end;
$$;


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
        'votes', public.game_ready_voter(room, p.user_id),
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

