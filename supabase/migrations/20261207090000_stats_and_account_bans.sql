-- Owner request 2026-12-05: a statistics page and an accounts page in the
-- dashboard, with the ability to ban an account.
--
-- * account_bans: a banned player cannot create or join a room, answer, or
--   write in any chat until the ban ends or is lifted. Enforced by triggers
--   on the tables, so no player function can get round it.
-- * admin_stats(days): counts for the statistics page (stats.view).
-- * admin_accounts / admin_account_detail / admin_ban_account /
--   admin_unban_account: the accounts page (accounts.manage).
-- Every ban and lift is written to the audit log.

insert into public.permissions (key, description, owner_default, sort) values
  ('accounts.manage', '{"ar": "الحسابات: البحث والتفاصيل والحظر"}', false, 75)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Account bans
-- ---------------------------------------------------------------------------
create table public.account_bans (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  reason     text check (reason is null or length(reason) <= 300),
  until      timestamptz,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  lifted_at  timestamptz,
  lifted_by  uuid references auth.users (id) on delete set null
);
comment on column public.account_bans.until is 'null = permanent.';
create index account_bans_user_idx on public.account_bans (user_id) where lifted_at is null;
create index account_bans_created_by_idx on public.account_bans (created_by);
create index account_bans_lifted_by_idx on public.account_bans (lifted_by);

alter table public.account_bans enable row level security;
create policy account_bans_select on public.account_bans for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('accounts.manage'));
-- Written only through admin_ban_account / admin_unban_account.

create trigger audit after insert or update on public.account_bans
  for each row execute function public.audit_row();

-- The ban a player is under now (null when none): {reason, until}.
create or replace function public.account_ban_of(uid uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('reason', b.reason, 'until', b.until)
    from public.account_bans b
   where b.user_id = uid and b.lifted_at is null and (b.until is null or b.until > now())
   order by b.until desc nulls first
   limit 1
$$;
revoke execute on function public.account_ban_of(uuid) from public, anon, authenticated;

-- The signed-in player's own ban, for the app.
create or replace function public.my_ban()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$ select public.account_ban_of((select auth.uid())) $$;
revoke execute on function public.my_ban() from public, anon;
grant execute on function public.my_ban() to authenticated;

-- Raises account_banned (with the ban as JSON in the detail) when uid is banned.
create or replace function public.assert_not_banned(uid uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare b jsonb := public.account_ban_of(uid);
begin
  if b is not null then
    raise exception 'account_banned' using errcode = '22023', detail = b::text;
  end if;
end;
$$;
revoke execute on function public.assert_not_banned(uuid) from public, anon, authenticated;

create or replace function public.block_banned()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare uid uuid := (to_jsonb(new) ->> case tg_table_name when 'rooms' then 'host_id' else 'user_id' end)::uuid;
begin
  if tg_table_name = 'room_players' then
    if new.status <> 'active' or (tg_op = 'UPDATE' and old.status = 'active') then
      return new;
    end if;
  end if;
  if uid is not null then
    perform public.assert_not_banned(uid);
  end if;
  return new;
end;
$$;
revoke execute on function public.block_banned() from public, anon, authenticated;

create trigger block_banned before insert on public.rooms
  for each row execute function public.block_banned();
create trigger block_banned before insert or update of status on public.room_players
  for each row execute function public.block_banned();
create trigger block_banned before insert on public.room_answers
  for each row execute function public.block_banned();
create trigger block_banned before insert on public.room_messages
  for each row execute function public.block_banned();
create trigger block_banned before insert on public.public_messages
  for each row execute function public.block_banned();

-- ---------------------------------------------------------------------------
-- Statistics (stats.view). days = null → all time.
-- ---------------------------------------------------------------------------
create or replace function public.admin_stats(days int default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  since timestamptz := case when days is null then '-infinity'::timestamptz else now() - make_interval(days => days) end;
  series_days int := least(coalesce(days, 30), 90);
  result jsonb;
begin
  if not public.has_permission('stats.view') then raise exception 'not allowed' using errcode = '42501'; end if;
  if days is not null and days <= 0 then perform public.room_error('bad_days'); end if;

  select jsonb_build_object(
    'accounts', (
      select jsonb_build_object(
        'registered', count(*) filter (where not coalesce(u.is_anonymous, false)),
        'guests', count(*) filter (where coalesce(u.is_anonymous, false)),
        'new_registered', count(*) filter (where not coalesce(u.is_anonymous, false) and u.created_at >= since),
        'new_guests', count(*) filter (where coalesce(u.is_anonymous, false) and u.created_at >= since))
      from auth.users u),
    'active', jsonb_build_object(
      'day', (select count(*) from public.profile_settings s where s.last_seen_at >= now() - interval '1 day'),
      'period', (select count(*) from public.profile_settings s where s.last_seen_at >= since)),
    'gold', (select count(distinct g.user_id) from public.tier_grants g join public.tiers t on t.id = g.tier_id
              where t.key = 'gold' and g.revoked_at is null and g.starts_at <= now()
                and (g.ends_at is null or g.ends_at > now())),
    'banned', (select count(distinct b.user_id) from public.account_bans b
                where b.lifted_at is null and (b.until is null or b.until > now())),
    'ad_rewards', (select count(*) from public.ad_rewards a where a.created_at >= since),
    'rooms', (
      select coalesce(jsonb_agg(x order by x.sort), '[]'::jsonb) from (
        select m.key, m.name, m.sort,
               count(r.id) as total,
               count(r.id) filter (where r.status = 'waiting') as waiting,
               count(r.id) filter (where r.status = 'playing') as playing,
               count(r.id) filter (where r.finished_at is not null) as finished,
               count(r.id) filter (where r.status = 'closed' and r.finished_at is null) as closed,
               coalesce((select jsonb_agg(jsonb_build_object('key', f.format_key, 'name', qf.name, 'total', f.n) order by f.n desc)
                           from (select r2.format_key, count(*) as n from public.rooms r2
                                  where r2.mode_id = m.id and r2.format_key is not null and r2.created_at >= since
                                  group by r2.format_key) f
                           left join public.question_formats qf on qf.key = f.format_key), '[]'::jsonb) as formats
          from public.game_modes m
          left join public.rooms r on r.mode_id = m.id and r.created_at >= since
         group by m.id, m.key, m.name, m.sort) x),
    'matches', (
      select jsonb_build_object(
        'finished', count(*),
        'avg_players', coalesce(round(avg(p.n), 1), 0))
      from public.rooms r
      cross join lateral (select count(*) as n from public.room_players rp where rp.room_id = r.id) p
      where r.finished_at is not null and r.finished_at >= since),
    'questions', (
      select jsonb_object_agg(s.status, s.n) from (
        select q.status, count(*) as n from public.questions q group by q.status) s),
    'daily', (
      select jsonb_agg(jsonb_build_object(
               'day', d.day,
               'registered', (select count(*) from auth.users u where not coalesce(u.is_anonymous, false)
                               and u.created_at >= d.day and u.created_at < d.day + 1),
               'guests', (select count(*) from auth.users u where coalesce(u.is_anonymous, false)
                           and u.created_at >= d.day and u.created_at < d.day + 1),
               'rooms', (select count(*) from public.rooms r
                          where r.created_at >= d.day and r.created_at < d.day + 1))
             order by d.day desc)
        from (select (current_date - g)::date as day from generate_series(0, series_days - 1) g) d)
  ) into result;
  return result;
end;
$$;
revoke execute on function public.admin_stats(int) from public, anon;
grant execute on function public.admin_stats(int) to authenticated;

-- ---------------------------------------------------------------------------
-- Accounts (accounts.manage)
-- ---------------------------------------------------------------------------
-- filter: all | registered | guest | gold | banned. Newest first.
create or replace function public.admin_accounts(search text default null, filter text default 'all',
                                                 lim int default 50, off int default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  q text := nullif(btrim(coalesce(search, '')), '');
  f text := coalesce(filter, 'all');
  gold uuid := (select id from public.tiers where key = 'gold');
  result jsonb;
begin
  if not public.has_permission('accounts.manage') then raise exception 'not allowed' using errcode = '42501'; end if;
  if f not in ('all', 'registered', 'guest', 'gold', 'banned') then perform public.room_error('bad_filter'); end if;
  lim := least(greatest(coalesce(lim, 50), 1), 200);
  off := greatest(coalesce(off, 0), 0);

  with base as (
    select u.id, u.email, coalesce(u.is_anonymous, false) as is_anonymous, u.created_at, u.last_sign_in_at,
           p.display_name, s.last_seen_at
      from auth.users u
      left join public.profiles p on p.id = u.id
      left join public.profile_settings s on s.user_id = u.id
     where (q is null
            or p.display_name ilike '%' || q || '%'
            or u.email ilike '%' || q || '%'
            or u.id::text = q)
       and (f = 'all'
            or (f = 'registered' and not coalesce(u.is_anonymous, false))
            or (f = 'guest' and coalesce(u.is_anonymous, false))
            or (f = 'gold' and exists (select 1 from public.tier_grants g
                                        where g.user_id = u.id and g.tier_id = gold and g.revoked_at is null
                                          and g.starts_at <= now() and (g.ends_at is null or g.ends_at > now())))
            or (f = 'banned' and public.account_ban_of(u.id) is not null))
  ), page as (
    select * from base order by created_at desc, id limit lim offset off
  )
  select jsonb_build_object(
    'total', (select count(*) from base),
    'items', coalesce((select jsonb_agg(jsonb_build_object(
        'id', pg.id,
        'email', pg.email,
        'display_name', pg.display_name,
        'is_anonymous', pg.is_anonymous,
        'created_at', pg.created_at,
        'last_seen_at', coalesce(pg.last_seen_at, pg.last_sign_in_at),
        'tier', (select t.key from public.tiers t where t.id = public.effective_tier_id(pg.id)),
        'tier_name', (select t.name from public.tiers t where t.id = public.effective_tier_id(pg.id)),
        'ban', public.account_ban_of(pg.id),
        'is_owner', exists (select 1 from public.app_owners o where o.user_id = pg.id)
      ) order by pg.created_at desc, pg.id) from page pg), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;
revoke execute on function public.admin_accounts(text, text, int, int) from public, anon;
grant execute on function public.admin_accounts(text, text, int, int) to authenticated;

create or replace function public.admin_account_detail(target uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare result jsonb;
begin
  if not public.has_permission('accounts.manage') then raise exception 'not allowed' using errcode = '42501'; end if;
  select jsonb_build_object(
    'id', u.id,
    'email', u.email,
    'is_anonymous', coalesce(u.is_anonymous, false),
    'providers', coalesce(u.raw_app_meta_data -> 'providers', '[]'::jsonb),
    'created_at', u.created_at,
    'last_seen_at', coalesce((select s.last_seen_at from public.profile_settings s where s.user_id = u.id), u.last_sign_in_at),
    'display_name', (select p.display_name from public.profiles p where p.id = u.id),
    'tier', (select t.key from public.tiers t where t.id = public.effective_tier_id(u.id)),
    'tier_name', (select t.name from public.tiers t where t.id = public.effective_tier_id(u.id)),
    'is_owner', exists (select 1 from public.app_owners o where o.user_id = u.id),
    'is_staff', exists (select 1 from public.staff_members m where m.user_id = u.id and m.revoked_at is null),
    'stats', coalesce((select jsonb_build_object('matches', ps.matches, 'wins', ps.wins,
                                                 'answers_total', ps.answers_total, 'answers_correct', ps.answers_correct)
                         from public.player_stats ps where ps.user_id = u.id),
                      jsonb_build_object('matches', 0, 'wins', 0, 'answers_total', 0, 'answers_correct', 0)),
    'rooms_created', (select count(*) from public.rooms r where r.host_id = u.id),
    'rooms_joined', (select count(distinct rp.room_id) from public.room_players rp where rp.user_id = u.id),
    'public_messages', (select count(*) from public.public_messages m where m.user_id = u.id),
    'reports_against', (select count(*) from public.chat_reports cr
                          join public.public_messages m on m.id = cr.message_id where m.user_id = u.id),
    'chat_restriction', public.chat_restriction(u.id),
    'ban', public.account_ban_of(u.id),
    'bans', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', b.id, 'reason', b.reason, 'until', b.until, 'created_at', b.created_at,
                         'created_by', (select p.display_name from public.profiles p where p.id = b.created_by),
                         'lifted_at', b.lifted_at,
                         'lifted_by', (select p.display_name from public.profiles p where p.id = b.lifted_by))
                       order by b.created_at desc)
                        from public.account_bans b where b.user_id = u.id), '[]'::jsonb),
    'recent_rooms', coalesce((select jsonb_agg(x order by x.created_at desc) from (
                       select r.code, r.status, r.created_at, m.key as mode_key, m.name as mode_name,
                              r.host_id = u.id as hosted
                         from public.room_players rp
                         join public.rooms r on r.id = rp.room_id
                         join public.game_modes m on m.id = r.mode_id
                        where rp.user_id = u.id
                        order by r.created_at desc limit 10) x), '[]'::jsonb)
  ) into result
  from auth.users u where u.id = target;
  if result is null then perform public.room_error('account_not_found'); end if;
  return result;
end;
$$;
revoke execute on function public.admin_account_detail(uuid) from public, anon;
grant execute on function public.admin_account_detail(uuid) to authenticated;

-- minutes = null → permanent. A new ban replaces the player's current one.
create or replace function public.admin_ban_account(target uuid, minutes int default null, reason text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare bid uuid;
begin
  if not public.has_permission('accounts.manage') then raise exception 'not allowed' using errcode = '42501'; end if;
  if not exists (select 1 from auth.users where id = target) then perform public.room_error('account_not_found'); end if;
  if target = (select auth.uid()) then perform public.room_error('cannot_ban_self'); end if;
  if exists (select 1 from public.app_owners where user_id = target) then perform public.room_error('cannot_ban_owner'); end if;
  if minutes is not null and minutes <= 0 then perform public.room_error('bad_minutes'); end if;
  update public.account_bans set lifted_at = now(), lifted_by = (select auth.uid())
   where user_id = target and lifted_at is null;
  insert into public.account_bans (user_id, reason, until, created_by)
  values (target, left(nullif(btrim(coalesce(reason, '')), ''), 300),
          case when minutes is null then null else now() + make_interval(mins => minutes) end,
          (select auth.uid()))
  returning id into bid;
  return bid;
end;
$$;
revoke execute on function public.admin_ban_account(uuid, int, text) from public, anon;
grant execute on function public.admin_ban_account(uuid, int, text) to authenticated;

create or replace function public.admin_unban_account(target uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('accounts.manage') then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.account_bans set lifted_at = now(), lifted_by = (select auth.uid())
   where user_id = target and lifted_at is null;
end;
$$;
revoke execute on function public.admin_unban_account(uuid) from public, anon;
grant execute on function public.admin_unban_account(uuid) to authenticated;
