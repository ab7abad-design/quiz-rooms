-- Step 20 (top ten mode).
-- Solo: every answer belongs to its first finder and shows to everyone at
-- once with name, picture and points (live reveal can be switched off).
-- Teams: the question goes to one team at a time; the team shares its
-- attempts (by number of teams: 2 teams → 5 each …); what a team finds locks,
-- then the same question passes to the next team. The first team is random,
-- then each question starts with the next one. A fixed rule (no draw) shows
-- its rule card once, before the first question.
-- All numbers are mode params, edited in the dashboard («القوانين والنقاط»):
--   top_ten_attempts, top_ten_rank_points, top_ten_lock, top_ten_live_reveal,
--   top_ten_team_attempts (list by team count, from 2 teams),
--   top_ten_team_rank_points, top_ten_team_duplicate_costs_attempt.

update public.game_modes
   set params = (params - 'team_duplicate_costs_attempt') || jsonb_build_object(
         'top_ten_lock', true,
         'top_ten_live_reveal', true,
         'top_ten_team_attempts', '[5, 3, 2, 2, 1]'::jsonb,
         'top_ten_team_rank_points', (select f.params -> 'rank_points' from public.question_formats f where f.key = 'top_ten'),
         'top_ten_team_duplicate_costs_attempt', coalesce(params -> 'team_duplicate_costs_attempt', 'false'::jsonb))
 where key = 'top_ten';
update public.game_modes set params = params || '{"top_ten_live_reveal": true}'::jsonb where key = 'quick';

alter table public.room_rounds
  add column team_order int[] not null default '{}',
  add column turn int not null default 0;

insert into public.ui_texts (key, locale, value) values
  ('room.error.not_your_turn', 'ar', 'ليس دور فريقك'),
  ('room.error.no_attempts', 'ar', 'انتهت محاولات فريقك')
on conflict (key, locale) do nothing;

-- Teams take turns on this round (team mode, a rotating mode, a top-ten question).
create or replace function public.game_turn_based(room uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select r.teams_enabled and m.team_delivery = 'team_rotation' and rr.format_key = 'top_ten'
      from public.rooms r
      join public.game_modes m on m.id = r.mode_id
      join public.room_rounds rr on rr.room_id = r.id and rr.round = r.round
     where r.id = room), false)
$$;
revoke execute on function public.game_turn_based(uuid) from public, anon, authenticated;

-- Top-ten answers lock to their first finder (add-on in quick, built in the top ten mode).
create or replace function public.game_top_ten_locks(room uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select 'first_correct' = any (rr.addons)
        or coalesce((public.game_format_params(r.mode_id, 'top_ten') ->> 'lock')::boolean, false)
      from public.rooms r
      join public.room_rounds rr on rr.room_id = r.id and rr.round = r.round
     where r.id = room), false)
$$;
revoke execute on function public.game_top_ten_locks(uuid) from public, anon, authenticated;

-- Attempts each team shares in its turn, by the number of teams playing.
create or replace function public.game_team_attempts(room uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (x.p -> 'team_attempts' ->> greatest(0, least(x.n - 2, jsonb_array_length(x.p -> 'team_attempts') - 1)))::int,
    (x.p ->> 'attempts')::int, 3)
  from (
    select public.game_format_params(r.mode_id, 'top_ten') as p,
           (select count(distinct pl.team) from public.room_players pl
             where pl.room_id = r.id and pl.status = 'active' and pl.team is not null)::int as n
      from public.rooms r where r.id = room
  ) x
$$;
revoke execute on function public.game_team_attempts(uuid) from public, anon, authenticated;

create or replace function public.game_team_used(room uuid, tm int)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum(a.attempts), 0)::int
    from public.room_answers a
    join public.room_players p on p.room_id = a.room_id and p.user_id = a.user_id
   where a.room_id = room and p.team = tm
     and a.round = (select r.round from public.rooms r where r.id = room)
$$;
revoke execute on function public.game_team_used(uuid, int) from public, anon, authenticated;

-- Passes the question to the next team. False when every team had its turn
-- (or nothing is left to find).
create or replace function public.game_next_turn(room uuid)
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
  if rr.turn >= cardinality(rr.team_order)
     or (select count(distinct p) from public.room_answers a, unnest(a.found) p
          where a.room_id = room and a.round = r.round)
        >= (select count(*) from public.question_answers where question_id = rr.question_id and is_correct) then
    return false;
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
revoke execute on function public.game_next_turn(uuid) from public, anon, authenticated;

create or replace function public.game_open_question(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  rr public.room_rounds;
  show_ms int := 0;
  opens timestamptz;
  ends timestamptz;
  max_extra int;
  teams int[];
  n int;
  k int;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select coalesce(max((a.params ->> 'show_ms')::int), 0) into show_ms
    from public.rule_addons a where a.key = any (rr.addons) and a.params ? 'show_ms';
  opens := now() + public.game_ms(show_ms);
  ends := opens + public.game_ms(r.question_time_ms);
  update public.room_rounds set opens_at = opens, deadline = ends where room_id = room and round = r.round;

  if public.game_turn_based(room) then
    -- Random first team on the first question, then each question starts with the next team.
    teams := array(select distinct p.team from public.room_players p
                    where p.room_id = room and p.status = 'active' and p.team is not null order by 1);
    n := coalesce(array_length(teams, 1), 0);
    if n > 0 then
      if r.round = 1 then
        k := floor(random() * n)::int;
      else
        select coalesce(array_position(teams, x.team_order[1]) - 1, 0) + r.round - 1 into k
          from public.room_rounds x where x.room_id = room and x.round = 1;
      end if;
      update public.room_rounds
         set team_order = array(select teams[1 + ((coalesce(k, 0) + i) % n)] from generate_series(0, n - 1) i),
             turn = 1
       where room_id = room and round = r.round;
    end if;
  end if;

  insert into public.room_answers (room_id, round, user_id, question_id)
  select room, r.round, p.user_id, rr.question_id
    from public.room_players p where p.room_id = room and p.status = 'active'
  on conflict do nothing;

  -- «تجميد منافس»: the target answers only after the freeze.
  update public.room_answers t
     set frozen_until = greatest(coalesce(t.frozen_until, opens),
                                 opens + public.game_ms(coalesce((l.params ->> 'seconds')::int, 0) * 1000))
    from public.room_answers s
    join public.lifelines l on l.key = s.lifeline
   where s.room_id = room and s.round = r.round and s.lifeline = 'freeze'
     and t.room_id = room and t.round = r.round and t.user_id = s.lifeline_target;

  select coalesce(max(extra_ms), 0) into max_extra from public.room_answers where room_id = room and round = r.round;
  update public.rooms
     set phase = 'question', phase_started_at = now(),
         phase_deadline = ends + public.game_ms(max_extra + public.setting_int('timer.answer_grace_ms'))
   where id = room;
end;
$$;
revoke execute on function public.game_open_question(uuid) from public, anon, authenticated;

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
      perform public.game_begin_round(room, 1);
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
      perform public.game_begin_round(room, r.round + 1);
    else
      null;
  end case;
end;
$$;
revoke execute on function public.game_next(uuid) from public, anon, authenticated;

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

  if rr.room_id is not null and r.phase not in ('intro', 'transition') then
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
