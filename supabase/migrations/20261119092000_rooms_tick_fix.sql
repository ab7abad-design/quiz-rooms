-- rooms_tick: the loop variables "p"/"r" clashed with table aliases of the
-- same name ("column reference p.room_id is ambiguous"), so every tick
-- failed. Renamed.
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

  update public.rooms rm set status = 'closed', finished_at = now()
   where rm.status = 'waiting'
     and rm.created_at < now() - make_interval(secs => public.setting_int('room.empty_close_ms') / 1000.0)
     and not exists (select 1 from public.room_players pl where pl.room_id = rm.id and pl.status = 'active');
end;
$$;
revoke execute on function public.rooms_tick() from public, anon, authenticated;
