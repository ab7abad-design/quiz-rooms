-- Step 22 (subscriptions and rewarded ads).
--
-- Plans: the gold plans live in store_products (one row per store). The
-- real price comes from the store; "price" is what the app shows until the
-- store answers (tests, web preview). Prices (SAR): daily 6 (24 h ticket, no
-- renewal), monthly 23, yearly 99 (badge «الأفضل قيمة»). Real store
-- verification is wired at publishing; until then test-mode accounts can
-- make a test purchase that goes through the same grant path.
--
-- Rewarded ads: a player watches ads by choice; each view counts only when
-- the ad network confirms it to the server (AdMob server-side verification,
-- through the admob-ssv edge function). After ads.required_views views the
-- same day, the player gets a reward: one gold match (used up by the next
-- room they create, which keeps the perks until it ends) or gold minutes.
-- The reward unlocks only the features in ads.unlocked_features. Progress
-- is kept for the day; a daily limit caps rewards. Test-mode accounts may
-- record test views without the network (development only).

alter table public.store_products add column price jsonb not null default '{}'::jsonb;
comment on column public.store_products.price is 'Shown until the store returns its own price, e.g. {"SAR": 23}.';

insert into public.store_products (tier_id, plan, store, product_id, duration_days, renewing, price, badge_text_key, sort)
select t.id, p.plan, s.store, p.product_id, p.days, p.renewing, p.price::jsonb, p.badge, p.sort
  from public.tiers t
 cross join (values ('google'), ('apple')) as s(store)
 cross join (values
   ('daily',   'gold_daily',   1,   false, '{"SAR": 6}',  null,                    10),
   ('monthly', 'gold_monthly', 30,  true,  '{"SAR": 23}', null,                    20),
   ('yearly',  'gold_yearly',  365, true,  '{"SAR": 99}', 'store.badge.best_value', 30)
 ) as p(plan, product_id, days, renewing, price, badge, sort)
 where t.key = 'gold'
on conflict (store, product_id) do nothing;

insert into public.ui_texts (key, locale, value) values
  ('store.badge.best_value', 'ar', 'الأفضل قيمة')
on conflict (key, locale) do nothing;

-- ---------------------------------------------------------------------------
-- Ads tables
-- ---------------------------------------------------------------------------
create table public.ad_rewards (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users (id) on delete cascade,
  kind        text not null check (kind in ('match', 'minutes')),
  starts_at   timestamptz not null default now(),
  ends_at     timestamptz,
  room_id     uuid references public.rooms (id) on delete set null,
  consumed_at timestamptz,
  created_at  timestamptz not null default now()
);
create index ad_rewards_user_idx on public.ad_rewards (user_id, created_at);

create table public.ad_views (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  transaction_id text not null unique,
  ad_unit        text,
  source         text not null check (source in ('ssv', 'test')),
  reward_id      uuid references public.ad_rewards (id) on delete set null,
  created_at     timestamptz not null default now()
);
create index ad_views_user_idx on public.ad_views (user_id, created_at);

alter table public.ad_rewards enable row level security;
alter table public.ad_views   enable row level security;
create policy ad_rewards_select on public.ad_rewards for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('tiers.grant'));
create policy ad_views_select on public.ad_views for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('tiers.grant'));

-- ---------------------------------------------------------------------------
-- Effective limits: tier limits plus active ad perks
-- ---------------------------------------------------------------------------
create or replace function public.ads_day_start()
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  select date_trunc('day', now() at time zone coalesce(public.setting('ads.day_timezone') #>> '{}', 'Asia/Riyadh'))
           at time zone coalesce(public.setting('ads.day_timezone') #>> '{}', 'Asia/Riyadh')
$$;
revoke execute on function public.ads_day_start() from public, anon, authenticated;

-- A reward is active while its minutes last, or (one match) until it is used
-- by a room and that room has ended.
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
       or (r.kind = 'match' and (r.consumed_at is null
                                 or exists (select 1 from public.rooms rm
                                             where rm.id = r.room_id and rm.status in ('waiting', 'playing')))))
   order by r.created_at
   limit 1
$$;
revoke execute on function public.ad_active_reward(uuid) from public, anon, authenticated;

create or replace function public.effective_limits(uid uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  base jsonb := public.tier_limits(public.effective_tier_id(uid));
  gold jsonb;
  k text;
begin
  if (public.ad_active_reward(uid)).id is null then return base; end if;
  gold := public.tier_limits((select id from public.tiers where key = 'gold'));
  for k in select jsonb_array_elements_text(coalesce(public.setting('ads.unlocked_features'), '[]')) loop
    if jsonb_typeof(gold -> k) = 'number' and jsonb_typeof(base -> k) = 'number' then
      base := base || jsonb_build_object(k, greatest((base ->> k)::numeric, (gold ->> k)::numeric));
    elsif jsonb_typeof(gold -> k) = 'boolean' then
      base := base || jsonb_build_object(k, coalesce((base ->> k)::boolean, false) or (gold ->> k)::boolean);
    elsif gold ? k then
      base := base || jsonb_build_object(k, gold -> k);
    end if;
  end loop;
  return base;
end;
$$;
revoke execute on function public.effective_limits(uuid) from public, anon, authenticated;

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
  return (public.effective_limits(uid) ->> feature)::int;
end;
$$;
revoke execute on function public.user_limit(uuid, text) from public, anon, authenticated;

create or replace function public.user_flag(uid uuid, feature text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$ select coalesce((public.effective_limits(uid) ->> feature)::boolean, false) $$;
revoke execute on function public.user_flag(uuid, text) from public, anon, authenticated;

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
    'limits', public.effective_limits((select auth.uid())),
    'expires_at', (select max(g.ends_at) from public.tier_grants g
                    where g.user_id = (select auth.uid()) and g.revoked_at is null
                      and g.tier_id = public.effective_tier_id((select auth.uid()))
                      and g.starts_at <= now() and (g.ends_at is null or g.ends_at > now()))
  )
  where (select auth.uid()) is not null
$$;
revoke execute on function public.my_tier() from public, anon;

-- A one-match reward is used by the next room its holder creates (unless
-- they are gold anyway); the perks stay until that room ends.
create or replace function public.ad_reward_on_room()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.host_id is not null
     and (select key from public.tiers where id = public.effective_tier_id(new.host_id)) is distinct from 'gold' then
    update public.ad_rewards set consumed_at = now(), room_id = new.id
     where id = (select r.id from public.ad_rewards r
                  where r.user_id = new.host_id and r.kind = 'match' and r.consumed_at is null
                  order by r.created_at limit 1);
  end if;
  return null;
end;
$$;
revoke execute on function public.ad_reward_on_room() from public, anon, authenticated;
create trigger ad_reward_on_room after insert on public.rooms
  for each row execute function public.ad_reward_on_room();

-- ---------------------------------------------------------------------------
-- Ad views and rewards
-- ---------------------------------------------------------------------------
create or replace function public.ad_status(uid uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  day timestamptz := public.ads_day_start();
  who text;
  active public.ad_rewards;
begin
  who := case when exists (select 1 from auth.users where id = uid and is_anonymous) then 'guest'
              else (select key from public.tiers where id = public.effective_tier_id(uid)) end;
  active := public.ad_active_reward(uid);
  return jsonb_build_object(
    'enabled', coalesce((public.setting('ads.enabled') #>> '{}')::boolean, false),
    'eligible', coalesce(public.setting('ads.audiences'), '[]'::jsonb) ? who,
    'required', public.setting_int('ads.required_views'),
    'watched', (select count(*) from public.ad_views
                 where user_id = uid and reward_id is null and created_at >= day),
    'rewards_today', (select count(*) from public.ad_rewards where user_id = uid and created_at >= day),
    'daily_limit', public.setting_int('ads.daily_limit'),
    'reward_kind', public.setting('ads.reward_kind') #>> '{}',
    'reward_minutes', public.setting_int('ads.reward_minutes'),
    'placements', coalesce(public.setting('ads.placements'), '[]'::jsonb),
    'active', case when active.id is not null then jsonb_build_object(
      'kind', active.kind, 'ends_at', active.ends_at, 'in_room', active.consumed_at is not null) end);
end;
$$;
revoke execute on function public.ad_status(uuid) from public, anon, authenticated;

create or replace function public.my_ad_status()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$ select public.ad_status(public.require_uid()) $$;
revoke execute on function public.my_ad_status() from public, anon;

-- Records one confirmed view; enough views the same day (within the daily
-- limit) turn into a reward. A transaction counts once.
create or replace function public.ad_record_view(uid uuid, txn text, unit text, src text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  day timestamptz := public.ads_day_start();
  inserted int;
  reward uuid;
begin
  if not coalesce((public.setting('ads.enabled') #>> '{}')::boolean, false) then
    return public.ad_status(uid);
  end if;
  insert into public.ad_views (user_id, transaction_id, ad_unit, source)
  values (uid, txn, unit, src)
  on conflict (transaction_id) do nothing;
  get diagnostics inserted = row_count;
  if inserted = 0 then return public.ad_status(uid); end if;

  if (select count(*) from public.ad_views where user_id = uid and reward_id is null and created_at >= day)
       >= public.setting_int('ads.required_views')
     and (select count(*) from public.ad_rewards where user_id = uid and created_at >= day)
       < public.setting_int('ads.daily_limit') then
    insert into public.ad_rewards (user_id, kind, ends_at)
    values (uid,
            case when public.setting('ads.reward_kind') #>> '{}' = 'minutes' then 'minutes' else 'match' end,
            case when public.setting('ads.reward_kind') #>> '{}' = 'minutes'
                 then now() + public.game_ms(public.setting_int('ads.reward_minutes') * 60000) end)
    returning id into reward;
    update public.ad_views set reward_id = reward
     where user_id = uid and reward_id is null and created_at >= day;
  end if;
  return public.ad_status(uid);
end;
$$;
revoke execute on function public.ad_record_view(uuid, text, text, text) from public, anon, authenticated;

-- Called only by the admob-ssv edge function after it checked Google's signature.
create or replace function public.ad_ssv_view(uid uuid, txn text, unit text)
returns jsonb
language sql
security definer
set search_path = ''
as $$ select public.ad_record_view(uid, txn, unit, 'ssv') $$;
revoke execute on function public.ad_ssv_view(uuid, text, text) from public, anon, authenticated;
grant execute on function public.ad_ssv_view(uuid, text, text) to service_role;

-- Development: test-mode accounts record a view without the ad network.
create or replace function public.ad_test_view()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('game.test_mode') then
    raise exception 'test mode only' using errcode = '42501';
  end if;
  return public.ad_record_view(public.require_uid(), 'test-' || gen_random_uuid(), null, 'test');
end;
$$;
revoke execute on function public.ad_test_view() from public, anon;

-- ---------------------------------------------------------------------------
-- Purchases: one grant path for store purchases (wired at publishing) and,
-- for now, test purchases by test-mode accounts.
-- ---------------------------------------------------------------------------
create or replace function public.grant_purchase(uid uuid, product public.store_products, txn text, src_store text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  pid uuid;
  ends timestamptz := case when product.duration_days is null then null
                           else now() + make_interval(days => product.duration_days) end;
begin
  insert into public.purchases (user_id, store, product_id, transaction_id, status, purchased_at, expires_at)
  values (uid, src_store, product.product_id, txn, 'active', now(), ends)
  returning id into pid;
  insert into public.tier_grants (user_id, tier_id, source, purchase_id, starts_at, ends_at)
  values (uid, product.tier_id, 'purchase', pid, now(), ends);
  return pid;
end;
$$;
revoke execute on function public.grant_purchase(uuid, public.store_products, text, text) from public, anon, authenticated;

create or replace function public.test_purchase(product uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.store_products;
begin
  if not public.has_permission('game.test_mode') then
    raise exception 'test mode only' using errcode = '42501';
  end if;
  if not public.is_registered() then perform public.room_error('sign_in_first'); end if;
  select * into p from public.store_products where id = product and enabled;
  if not found then perform public.room_error('bad_product'); end if;
  perform public.grant_purchase(public.require_uid(), p, 'test-' || gen_random_uuid(), p.store);
  return public.my_tier();
end;
$$;
revoke execute on function public.test_purchase(uuid) from public, anon;

insert into public.ui_texts (key, locale, value) values
  ('room.error.sign_in_first', 'ar', 'سجّل الدخول أولاً'),
  ('room.error.bad_product', 'ar', 'هذه الخطة غير متاحة')
on conflict (key, locale) do nothing;
