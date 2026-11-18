-- Top ten screens: the question shows alone for a short reading time (no
-- timer on screen), then the answer box and the ten slots appear under it.
-- The reading time is a mode param (top_ten_read_ms), edited in the
-- dashboard; 3 s in the top ten mode, off in the quick mode.

update public.game_modes set params = params || '{"top_ten_read_ms": 3000}'::jsonb where key = 'top_ten';
update public.game_modes set params = params || '{"top_ten_read_ms": 0}'::jsonb where key = 'quick';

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
  -- Reading time: the question shows alone first; answering (and its timer)
  -- starts after it, so it never eats into the player's time.
  show_ms := show_ms + coalesce((public.game_format_params(r.mode_id, rr.format_key) ->> 'read_ms')::int, 0);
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
