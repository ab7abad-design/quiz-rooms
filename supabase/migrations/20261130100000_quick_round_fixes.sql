-- Step 23, A4 completion.
-- * Bluff: the real answer reached every player as key 'c' (and a fake's key
--   was md5 of its text), so the answer could be read from the response.
--   Players now get per-round salted keys; stored keys stay as they are.
-- * Bluff pick lists the player's own fake and the removed answers, flagged.
-- * Reveal: each player's choice, and who wrote / picked each bluff answer.
-- * Rule card: unsuitable lifelines, uses left; no lifeline after «جاهز».
-- * Teams: no ready and no start while a team is empty.

alter table public.room_rounds add column pick_salt uuid not null default gen_random_uuid();

create or replace function public.game_pick_key(salt uuid, pick_key text)
returns text
language sql
immutable
set search_path = ''
as $$
  select left(md5(salt::text || ':' || pick_key), 12)
$$;
revoke execute on function public.game_pick_key(uuid, text) from public, anon, authenticated;

create or replace function public.room_has_empty_team(r public.rooms)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from generate_series(1, r.team_count) t(n)
     where not exists (select 1 from public.room_players p
                        where p.room_id = r.id and p.status = 'active' and p.team = t.n))
$$;
revoke execute on function public.room_has_empty_team(public.rooms) from public, anon, authenticated;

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
                             from public.question_answers qa where qa.question_id = rr.question_id), '[]'::jsonb),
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
  picked text;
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
    -- The client only knows opaque keys.
    select o ->> 'key' into picked
      from jsonb_array_elements(rr.pick_options) o
     where public.game_pick_key(rr.pick_salt, o ->> 'key') = answer ->> 'pick'
       and not (o ->> 'key') = any (a.removed);
    if picked is null then
      perform public.room_error('bad_answer');
    end if;
    if a.fake_norm is not null and picked = left(md5(a.fake_norm), 10) then
      perform public.room_error('own_fake');
    end if;
    update public.room_answers set pick = picked, picked_at = now()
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
    -- The board: only the side on turn answers; in a team, its leader.
    if public.game_side_of(room, uid) is distinct from rr.sides[rr.turn] then
      perform public.room_error('not_your_turn');
    end if;
    if r.teams_enabled and uid is distinct from public.game_team_leader(room, rr.sides[rr.turn]::int) then
      perform public.room_error('leader_answers');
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
      select id into q from public.game_question_pool(room, rr.category_id, rr.format_key, need_media) as id
       order by random() limit 1;
      if q is null then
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

create or replace function public.room_try_start(room uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  active int;
  ready int;
  unteamed int;
  teams_used int;
  teams_ready int;
  due boolean;
begin
  select * into r from public.rooms where id = room for update;
  if r.status <> 'waiting' then return false; end if;
  select count(*), count(*) filter (where is_ready), count(*) filter (where team is null),
         count(distinct team), count(distinct team) filter (where is_ready)
    into active, ready, unteamed, teams_used, teams_ready
    from public.room_players where room_id = room and status = 'active';

  if active < public.setting_int('room.min_players')
     or (r.teams_enabled and (unteamed > 0 or teams_used < 2 or public.room_has_empty_team(r))) then
    -- Not startable: the countdown stops until it can run again.
    if r.ready_deadline is not null then
      update public.rooms set ready_deadline = null where id = room;
    end if;
    return false;
  end if;

  if ready = active then
    update public.rooms set status = 'playing', started_at = now(), ready_deadline = null where id = room;
    return true;
  end if;

  -- Does the countdown run? Solo: enough players ready. Teams: a ready
  -- player in every team in use.
  due := case when r.teams_enabled then teams_ready >= teams_used
              else ready >= public.room_lobby_int(r, 'lobby_start_min_ready', 2) end;
  if not due then
    if r.ready_deadline is not null then
      update public.rooms set ready_deadline = null where id = room;
    end if;
    return false;
  end if;
  if r.ready_deadline is null then
    update public.rooms
       set ready_deadline = now() + make_interval(secs => public.room_countdown_ms(r) / 1000.0)
     where id = room;
    return false;
  end if;
  if r.ready_deadline <= now() then
    update public.rooms set status = 'playing', started_at = now(), ready_deadline = null where id = room;
    return true;
  end if;
  return false;
end;
$$;
revoke execute on function public.room_try_start(uuid) from public, anon, authenticated;

create or replace function public.set_ready(room uuid, ready boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  me public.room_players;
  board boolean;
  have int;
  active int;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  select * into me from public.room_players where room_id = room and user_id = uid and status = 'active';
  if not found then raise exception 'not a member' using errcode = '42501'; end if;

  if ready then
    select count(*) into active from public.room_players where room_id = room and status = 'active';
    if active < public.setting_int('room.min_players') then perform public.room_error('need_players'); end if;
    if r.teams_enabled and me.team is null then perform public.room_error('choose_team_first'); end if;
    if r.teams_enabled and public.room_has_empty_team(r) then perform public.room_error('teams_unbalanced'); end if;
    board := (select delivery from public.game_modes where id = r.mode_id) = 'board_turns';
    if board and r.teams_enabled then
      -- Ready once the team's leader has picked the team's categories.
      select count(*) into have from public.room_category_picks k
        join public.room_players p on p.room_id = k.room_id and p.user_id = k.user_id
       where k.room_id = room and p.team = me.team and p.team_leader;
    else
      select count(*) into have from public.room_category_picks where room_id = room and user_id = uid;
    end if;
    if have < public.room_pick_quota(r) then perform public.room_error('pick_first'); end if;
  end if;

  update public.room_players set is_ready = ready where room_id = room and user_id = uid;
  perform public.room_try_start(room);
end;
$$;
revoke execute on function public.set_ready(uuid, boolean) from public, anon;

create or replace function public.start_now(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  active int;
  unteamed int;
  teams_used int;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  if r.host_id is distinct from uid then raise exception 'host only' using errcode = '42501'; end if;
  if not public.room_lobby_flag(r, 'lobby_early_start', true) then perform public.room_error('early_start_off'); end if;
  select count(*), count(*) filter (where team is null), count(distinct team)
    into active, unteamed, teams_used
    from public.room_players where room_id = room and status = 'active';
  if active < public.setting_int('room.min_players') then perform public.room_error('need_players'); end if;
  if r.teams_enabled and (unteamed > 0 or teams_used < 2 or public.room_has_empty_team(r)) then perform public.room_error('teams_unbalanced'); end if;
  update public.rooms set status = 'playing', started_at = now(), ready_deadline = null where id = room;
end;
$$;
revoke execute on function public.start_now(uuid) from public, anon;
