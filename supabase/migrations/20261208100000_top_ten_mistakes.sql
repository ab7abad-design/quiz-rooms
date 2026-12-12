-- Owner's list 2026-12-12, item 2: top ten counts mistakes instead of attempts.
-- New top-ten parameter count_wrong_only (dashboard switch «احسب الأخطاء فقط»):
-- when on, the "attempts" number is the number of wrong guesses allowed, and
-- correct guesses cost nothing. Off in the format's defaults (quick and the
-- board give one answer only); on for «حسب النمط», as the owner asked.

update public.question_formats
   set params = params || '{"count_wrong_only": false}'::jsonb
 where key = 'top_ten';
update public.game_modes
   set params = params || '{"top_ten_count_wrong_only": true}'::jsonb
 where key = 'by_format';

create or replace function public.game_top_ten_wrong_only(room uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select (public.game_format_params(r.mode_id, 'top_ten') ->> 'count_wrong_only')::boolean
                     from public.rooms r where r.id = room), false)
$$;
revoke execute on function public.game_top_ten_wrong_only(uuid) from public, anon, authenticated;

create or replace function public.game_team_used(room uuid, tm int)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  -- With «احسب الأخطاء فقط» only wrong guesses use up the team's tries.
  select coalesce(sum(case when public.game_top_ten_wrong_only(room) then a.wrong else a.attempts end), 0)::int
    from public.room_answers a
    join public.room_players p on p.room_id = a.room_id and p.user_id = a.user_id
   where a.room_id = room and p.team = tm
     and a.round = (select r.round from public.rooms r where r.id = room)
$$;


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
                        and ((case when coalesce((fp ->> 'count_wrong_only')::boolean, false)
                                   then ra.wrong + case when pos is null then 1 else 0 end
                                   else ra.attempts + 1 end) >= coalesce((fp ->> 'attempts')::int, 3)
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

