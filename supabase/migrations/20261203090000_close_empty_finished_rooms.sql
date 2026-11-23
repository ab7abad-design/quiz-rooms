-- Rooms that finished and then emptied before 20261202090000 stayed
-- "finished" for ever (only waiting and playing rooms closed when the last
-- player left). New ones close by themselves now; close the old ones too.
update public.rooms r
   set status = 'closed'
 where r.status = 'finished'
   and not exists (select 1 from public.room_players p
                    where p.room_id = r.id and p.status = 'active');
