-- Step 23 review (owner's notes, round 2):
-- * The rooms page opens on «الكل»: list_rooms and quick_join_code take an
--   empty mode for every mode, and each listed room says its mode.
-- * The waiting room shows only categories that can be played in the room:
--   on the board, complete ones (as before); elsewhere, ones with at least
--   one approved question for the room's mode.

drop function public.list_rooms(text);
create function public.list_rooms(mode_key text)
returns table (id uuid, code text, name text, host_name text, host_gold boolean, host_bot jsonb,
               players int, max_players int, teams_enabled boolean, is_private boolean,
               status text, round int, total_rounds int, rounds int, category_count int,
               question_time_ms int, group_names jsonb, created_at timestamptz, mode_key text)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id,
         -- A private room's code is never listed: it is joined by code or link.
         case when r.is_private or r.status <> 'waiting' then null else r.code end,
         r.name,
         (select p.display_name from public.room_players p where p.room_id = r.id and p.user_id = r.host_id),
         public.user_is_top_tier(r.host_id),
         (select pr.bot from public.profiles pr where pr.id = r.host_id),
         (select count(*)::int from public.room_players p where p.room_id = r.id and p.status = 'active'),
         r.max_players, r.teams_enabled, r.is_private, r.status, r.round, r.total_rounds,
         r.rounds, r.category_count, r.question_time_ms,
         coalesce((select jsonb_agg(g.name order by g.sort) from public.question_groups g
                    where g.id = any (r.group_ids)), '[]'),
         r.created_at, m.key
  from public.rooms r join public.game_modes m on m.id = r.mode_id
  where (nullif(list_rooms.mode_key, '') is null or m.key = list_rooms.mode_key)
    and m.enabled and r.status in ('waiting', 'playing')
    and (select auth.uid()) is not null
    and not exists (select 1 from public.room_bans b where b.room_id = r.id and b.user_id = (select auth.uid()))
    and exists (select 1 from public.room_players p where p.room_id = r.id and p.status = 'active')
  order by (r.status = 'waiting') desc, r.created_at desc
  limit public.setting_int('room.list_limit')
$$;
revoke execute on function public.list_rooms(text) from public, anon;
grant execute on function public.list_rooms(text) to authenticated;

create or replace function public.quick_join_code(mode_key text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  found_code text;
begin
  select r.code into found_code
    from public.rooms r join public.game_modes m on m.id = r.mode_id
   where (nullif(quick_join_code.mode_key, '') is null or m.key = quick_join_code.mode_key) and m.enabled and r.status = 'waiting' and not r.is_private
     and not exists (select 1 from public.room_bans b where b.room_id = r.id and b.user_id = uid)
     and not exists (select 1 from public.room_players p
                      where p.room_id = r.id and p.user_id = uid and p.status = 'active')
     and (select count(*) from public.room_players p where p.room_id = r.id and p.status = 'active')
         between 1 and r.max_players - 1
   order by r.created_at desc
   limit 1;
  if found_code is null then perform public.room_error('no_rooms'); end if;
  return found_code;
end;
$$;
revoke execute on function public.quick_join_code(text) from public, anon;
grant execute on function public.quick_join_code(text) to authenticated;

create or replace function public.room_categories(room uuid)
returns setof uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  board boolean;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  board := (select m.delivery = 'board_turns' from public.game_modes m where m.id = r.mode_id);
  return query
    select qc.id from public.question_categories qc
     where qc.group_id = any (r.group_ids) and qc.enabled
       and case when board then public.board_category_complete(room, qc.id)
                else exists (select 1 from public.questions q
                               join public.question_modes qm on qm.question_id = q.id
                              where q.category_id = qc.id and q.status = 'approved'
                                and qm.mode_id = r.mode_id) end;
end;
$$;
revoke execute on function public.room_categories(uuid) from public, anon;
grant execute on function public.room_categories(uuid) to authenticated;
