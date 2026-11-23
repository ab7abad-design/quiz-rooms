-- A one-match ad reward lasted as long as its room was waiting or playing.
-- «العب مرة أخرى» (step 23, A6) puts the same room back to waiting, so the
-- reward came back on every replay. Now:
-- * the reward ends for good when its match ends (finished or closed);
-- * a replayed room is brought back inside the host's current limits
--   (rounds, board categories, teams; seats never below the players there).

alter table public.ad_rewards add column ended_at timestamptz;
comment on column public.ad_rewards.ended_at is 'A one-match reward: when its match ended (it does not come back).';

-- Rewards whose match already ended.
update public.ad_rewards a
   set ended_at = coalesce(r.finished_at, now())
  from public.rooms r
 where a.room_id = r.id and a.kind = 'match' and a.ended_at is null
   and r.status in ('finished', 'closed');

create or replace function public.ad_active_reward(uid uuid)
returns public.ad_rewards
language sql
stable
security definer
set search_path = ''
as $$
  select r.* from public.ad_rewards r
   where r.user_id = uid
     and coalesce((public.setting('ads.enabled') #>> '{}')::boolean, false)
     and ((r.kind = 'minutes' and now() >= r.starts_at and now() < r.ends_at)
       or (r.kind = 'match' and r.ended_at is null
           and (r.consumed_at is null
                or exists (select 1 from public.rooms rm
                            where rm.id = r.room_id and rm.status in ('waiting', 'playing')))))
   order by r.created_at
   limit 1
$$;
revoke execute on function public.ad_active_reward(uuid) from public, anon, authenticated;

-- The match of a one-match reward ended: the reward is spent.
create or replace function public.ad_reward_on_room_end()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.ad_rewards set ended_at = now()
   where room_id = new.id and kind = 'match' and ended_at is null;
  return null;
end;
$$;
revoke execute on function public.ad_reward_on_room_end() from public, anon, authenticated;
create trigger ad_reward_on_room_end after update of status on public.rooms
  for each row when (new.status in ('finished', 'closed') and old.status is distinct from new.status)
  execute function public.ad_reward_on_room_end();

create or replace function public.room_restart(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  host uuid := (select host_id from public.rooms where id = room);
  here int := (select count(*)::int from public.room_players where room_id = room and status = 'active');
begin
  delete from public.room_answers where room_id = room;
  delete from public.room_rounds where room_id = room;
  delete from public.room_board where room_id = room;
  delete from public.room_category_picks where room_id = room;
  delete from public.kick_votes where room_id = room;
  update public.rooms
     set status = 'waiting', started_at = null, finished_at = null,
         phase = null, phase_started_at = null, phase_deadline = null,
         round = 0, total_rounds = null, leader_ids = '{}', board_order = '{}', board_turn = 0,
         ready_deadline = null, countdown_resets = 0
   where id = room;
  -- Back inside the host's limits now (a spent ad reward no longer counts).
  if host is not null then
    update public.rooms r
       set rounds = case when r.rounds is null then null
                         else greatest(1, least(r.rounds, public.user_limit(host, 'max_rounds'))) end,
           category_count = case when r.category_count is null then null
                                 else greatest(1, least(r.category_count, public.user_limit(host, 'board_categories'))) end,
           max_players = greatest(least(r.max_players, public.user_limit(host, 'max_players')), here),
           team_count = greatest(2, least(r.team_count, public.user_limit(host, 'max_teams')))
     where r.id = room;
  end if;
  update public.room_players set is_ready = false, phase_ready = null, wants_again = false
   where room_id = room;
end;
$$;
revoke execute on function public.room_restart(uuid) from public, anon, authenticated;
