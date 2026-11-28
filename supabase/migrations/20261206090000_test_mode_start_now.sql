-- The owner could not test alone: in a mode that lets the host start early,
-- the app shows «ابدأ الآن» (start_now, which needs the minimum players)
-- instead of the test-mode button. Now start_now starts at once for anyone
-- with game.test_mode, as force_start does. Fixed on the server, so the
-- installed APK needs no update.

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
  -- Test mode (owner / testers): «ابدأ الآن» starts at once, alone, with no
  -- requirements, like the test button the app hides when this one shows.
  if public.has_permission('game.test_mode') then
    update public.rooms set status = 'playing', started_at = now(), ready_deadline = null where id = room;
    return;
  end if;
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
grant execute on function public.start_now(uuid) to authenticated;
