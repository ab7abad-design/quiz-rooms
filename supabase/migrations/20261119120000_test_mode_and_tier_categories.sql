-- Owner requests during step 17:
--  * "test mode" permission: start a game at once, alone and with no
--    picks/ready/teams, and create rooms beyond tier limits.
--  * categories reserved for a tier (e.g. gold): visible to everyone,
--    pickable only from that tier up.
--  * top ten solo: answers are revealed live to everyone with the finder's
--    name and points (mode option; played from step 20).

insert into public.permissions (key, description, owner_default, sort) values
  ('game.test_mode', '{"ar": "وضع التجربة: بدء اللعبة فوراً بلا حد أدنى ولا متطلبات، وإنشاء غرف فوق حدود المستوى"}', true, 135)
on conflict (key) do nothing;

update public.game_modes
   set params = params || '{"solo_live_reveal": true}'
 where key = 'top_ten' and not params ? 'solo_live_reveal';

-- ---------------------------------------------------------------------------
-- Categories reserved for a tier
-- ---------------------------------------------------------------------------
alter table public.question_categories
  add column required_tier_id uuid references public.tiers (id) on delete set null;
comment on column public.question_categories.required_tier_id is
  'null = everyone; otherwise only players whose tier rank is at least this tier''s rank may pick it.';

create or replace function public.user_tier_rank(uid uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$ select rank from public.tiers where id = public.effective_tier_id(uid) $$;
revoke execute on function public.user_tier_rank(uuid) from public, anon, authenticated;

create or replace function public.can_pick_category(uid uuid, category uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select t.rank <= public.user_tier_rank(uid)
                     from public.question_categories c
                     join public.tiers t on t.id = c.required_tier_id
                    where c.id = category), true)
$$;
revoke execute on function public.can_pick_category(uuid, uuid) from public, anon, authenticated;

-- my_tier also returns the rank so the app can show which categories are locked.
create or replace function public.my_tier()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'tier', (select jsonb_build_object('id', t.id, 'key', t.key, 'name', t.name, 'badge', t.badge, 'rank', t.rank)
               from public.tiers t where t.id = public.effective_tier_id((select auth.uid()))),
    'limits', public.tier_limits(public.effective_tier_id((select auth.uid()))),
    'expires_at', (select max(g.ends_at) from public.tier_grants g
                    where g.user_id = (select auth.uid()) and g.revoked_at is null
                      and g.tier_id = public.effective_tier_id((select auth.uid()))
                      and g.starts_at <= now() and (g.ends_at is null or g.ends_at > now()))
  )
  where (select auth.uid()) is not null
$$;
revoke execute on function public.my_tier() from public, anon;

-- my_account: adds test_mode so the app shows the "start now" button.
create or replace function public.my_account()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  visible jsonb := public.setting('account.visible_stats');
  s public.player_stats;
  best_mode jsonb;
  best_cat jsonb;
  stats jsonb := '{}'::jsonb;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  select * into s from public.player_stats where user_id = uid;

  select m.name into best_mode
    from public.player_stats_breakdown b join public.game_modes m on m.id = b.mode_id
   where b.user_id = uid group by m.id, m.name
   order by sum(b.answers_correct) desc limit 1;
  select c.name into best_cat
    from public.player_stats_breakdown b join public.question_categories c on c.id = b.category_id
   where b.user_id = uid group by c.id, c.name
   order by sum(b.answers_correct) desc limit 1;

  if visible ? 'matches' then stats := stats || jsonb_build_object('matches', coalesce(s.matches, 0)); end if;
  if visible ? 'wins' then stats := stats || jsonb_build_object('wins', coalesce(s.wins, 0)); end if;
  if visible ? 'correct_pct' then
    stats := stats || jsonb_build_object('correct_pct',
      case when coalesce(s.answers_total, 0) = 0 then null
           else round(100.0 * s.answers_correct / s.answers_total) end);
  end if;
  if visible ? 'best_mode' then stats := stats || jsonb_build_object('best_mode', best_mode); end if;
  if visible ? 'best_category' then stats := stats || jsonb_build_object('best_category', best_cat); end if;

  return jsonb_build_object(
    'id', uid,
    'is_guest', not public.is_registered(),
    'email', (select email from auth.users where id = uid),
    'profile', (select to_jsonb(p) - 'created_at' - 'updated_at' from public.profiles p where p.id = uid),
    'settings', (select to_jsonb(ps) - 'user_id' - 'updated_at' - 'last_seen_at'
                   from public.profile_settings ps where ps.user_id = uid),
    'tier', public.my_tier(),
    'stats', stats,
    'matches_played', coalesce(s.matches, 0),
    'test_mode', public.has_permission('game.test_mode')
  );
end;
$$;
revoke execute on function public.my_account() from public, anon;

-- pick_categories: a tier-reserved category needs that tier (or test mode).
create or replace function public.pick_categories(room uuid, category_ids uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  m public.game_modes;
  me public.room_players;
  board boolean;
  picks uuid[] := array(select distinct unnest(coalesce(category_ids, '{}')));
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  select * into me from public.room_players where room_id = room and user_id = uid and status = 'active';
  if not found then raise exception 'not a member' using errcode = '42501'; end if;
  select * into m from public.game_modes where id = r.mode_id;
  board := m.delivery = 'board_turns';

  if coalesce(array_length(picks, 1), 0) > public.room_pick_quota(r) then
    perform public.room_error('too_many_picks');
  end if;
  if exists (select 1 from unnest(picks) c
              where not exists (select 1 from public.question_categories qc
                                 where qc.id = c and qc.enabled and qc.group_id = any (r.group_ids))) then
    perform public.room_error('bad_category');
  end if;
  if not public.has_permission('game.test_mode')
     and exists (select 1 from unnest(picks) c where not public.can_pick_category(uid, c)) then
    perform public.room_error('tier_required');
  end if;

  if board and r.teams_enabled then
    if me.team is null then perform public.room_error('choose_team_first'); end if;
    if not me.team_leader then
      if exists (select 1 from public.room_players where room_id = room and team = me.team
                  and team_leader and status = 'active') then
        perform public.room_error('leader_picks');
      end if;
      update public.room_players set team_leader = true where room_id = room and user_id = uid;
    end if;
  end if;
  if board and exists (select 1 from public.room_category_picks
                        where room_id = room and user_id <> uid and category_id = any (picks)) then
    perform public.room_error('category_taken');
  end if;

  delete from public.room_category_picks where room_id = room and user_id = uid;
  insert into public.room_category_picks (room_id, user_id, category_id)
  select room, uid, c from unnest(picks) c;
end;
$$;
revoke execute on function public.pick_categories(uuid, uuid[]) from public, anon;

-- ---------------------------------------------------------------------------
-- Test mode
-- ---------------------------------------------------------------------------

-- Host with test mode: start now, whatever the players, picks or teams.
create or replace function public.force_start(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
begin
  if not public.has_permission('game.test_mode') then
    raise exception 'test mode only' using errcode = '42501';
  end if;
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  if r.host_id is distinct from uid then raise exception 'host only' using errcode = '42501'; end if;
  update public.rooms set status = 'playing', started_at = now(), ready_deadline = null where id = room;
end;
$$;
revoke execute on function public.force_start(uuid) from public, anon;

-- user_limit: test mode lifts tier limits (rooms still need sane numbers).
create or replace function public.user_limit(uid uuid, feature text)
returns int
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if uid = (select auth.uid()) and public.has_permission('game.test_mode') then
    return public.setting_int('test_mode.max_limit');
  end if;
  return (public.tier_limits(public.effective_tier_id(uid)) ->> feature)::int;
end;
$$;
revoke execute on function public.user_limit(uuid, text) from public, anon, authenticated;

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('test_mode.max_limit', '100', 'int', 'staff', '{"ar": "الحد الأعلى للأرقام في وضع التجربة (جولات، مشاركون، فئات، فرق)"}', false)
on conflict (key) do nothing;
