-- Accounts, tiers (levels), grants, store products, purchases, statistics.
-- Guests are Supabase anonymous users: same id after linking Google/Apple,
-- so their stats move with them automatically.

create table public.avatars (
  id         uuid primary key default gen_random_uuid(),
  file_path  text not null,
  enabled    boolean not null default true,
  sort       int not null default 0,
  created_at timestamptz not null default now()
);

-- Public part of a player's profile (anyone may read it).
create table public.profiles (
  id                 uuid primary key references auth.users (id) on delete cascade,
  display_name       text check (display_name is null or length(btrim(display_name)) between 1 and 40),
  avatar_id          uuid references public.avatars (id) on delete set null,
  custom_avatar_path text,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

-- Private part (only the player reads it).
create table public.profile_settings (
  user_id       uuid primary key references auth.users (id) on delete cascade,
  locale        text not null default 'ar' check (locale ~ '^[a-z]{2}$'),
  sounds_on     boolean not null default true,
  notifications boolean not null default true,
  last_seen_at  timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create table public.tiers (
  id          uuid primary key default gen_random_uuid(),
  key         text not null unique,
  name        jsonb not null check (name ? 'ar'),
  badge       jsonb not null default '{}'::jsonb,
  rank        int not null default 0,
  default_for text unique check (default_for in ('guest', 'registered')),
  enabled     boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
comment on column public.tiers.rank is 'Higher rank wins when a player holds several active grants.';
comment on column public.tiers.default_for is 'The tier a player has with no active grant.';

create table public.tier_features (
  key           text primary key,
  name          jsonb not null check (name ? 'ar'),
  value_type    text not null check (value_type in ('int', 'bool')),
  default_value jsonb not null,
  sort          int not null default 0,
  updated_at    timestamptz not null default now()
);
comment on table public.tier_features is 'A new row here appears as an option in every tier (default_value until set).';

create table public.tier_feature_values (
  tier_id     uuid not null references public.tiers (id) on delete cascade,
  feature_key text not null references public.tier_features (key) on update cascade on delete cascade,
  value       jsonb not null,
  primary key (tier_id, feature_key)
);

create table public.tier_grants (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users (id) on delete cascade,
  tier_id     uuid not null references public.tiers (id) on delete cascade,
  source      text not null check (source in ('purchase', 'admin', 'trial')),
  purchase_id uuid,
  starts_at   timestamptz not null default now(),
  ends_at     timestamptz,
  granted_by  uuid references auth.users (id) on delete set null,
  revoked_at  timestamptz,
  revoked_by  uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  check (ends_at is null or ends_at > starts_at)
);
create index tier_grants_user_idx on public.tier_grants (user_id) where revoked_at is null;

create table public.store_products (
  id              uuid primary key default gen_random_uuid(),
  tier_id         uuid not null references public.tiers (id) on delete cascade,
  plan            text not null,
  store           text not null check (store in ('google', 'apple')),
  product_id      text not null,
  duration_days   int check (duration_days > 0),
  renewing        boolean not null default true,
  strike_price    jsonb not null default '{}'::jsonb,
  discount_pct    numeric check (discount_pct between 0 and 100),
  badge_text_key  text,
  enabled         boolean not null default true,
  sort            int not null default 0,
  updated_at      timestamptz not null default now(),
  unique (store, product_id)
);
comment on column public.store_products.strike_price is 'Crossed-out price shown in the app, e.g. {"SAR": 50}. Real price is set in the store.';

create table public.purchases (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  store          text not null check (store in ('google', 'apple')),
  product_id     text not null,
  transaction_id text not null,
  status         text not null check (status in ('active', 'expired', 'refunded', 'cancelled')),
  purchased_at   timestamptz not null,
  expires_at     timestamptz,
  verified_at    timestamptz not null default now(),
  raw            jsonb not null default '{}'::jsonb,
  unique (store, transaction_id)
);
create index purchases_user_idx on public.purchases (user_id);

alter table public.tier_grants
  add constraint tier_grants_purchase_fk foreign key (purchase_id) references public.purchases (id) on delete set null;

create table public.player_stats (
  user_id         uuid primary key references auth.users (id) on delete cascade,
  matches         int not null default 0,
  wins            int not null default 0,
  answers_total   int not null default 0,
  answers_correct int not null default 0,
  updated_at      timestamptz not null default now()
);

create table public.player_stats_breakdown (
  user_id         uuid not null references auth.users (id) on delete cascade,
  mode_id         uuid not null references public.game_modes (id) on delete cascade,
  category_id     uuid not null references public.question_categories (id) on delete cascade,
  matches         int not null default 0,
  answers_total   int not null default 0,
  answers_correct int not null default 0,
  primary key (user_id, mode_id, category_id)
);

do $$
declare
  t text;
begin
  foreach t in array array['profiles', 'profile_settings', 'tiers', 'tier_features', 'store_products', 'player_stats'] loop
    execute format('create trigger %I before update on public.%I for each row execute function public.set_updated_at()', t || '_updated_at', t);
  end loop;
end;
$$;

-- A custom photo is for registered players only.
create or replace function public.guard_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.custom_avatar_path is not null
     and new.custom_avatar_path is distinct from old.custom_avatar_path
     and coalesce((select is_anonymous from auth.users where id = new.id), true) then
    raise exception 'guests cannot upload a custom photo' using errcode = '42501';
  end if;
  return new;
end;
$$;
create trigger guard_profile before update on public.profiles
  for each row execute function public.guard_profile();

-- Every new auth user (guest or registered) gets a profile, settings and stats.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id) on conflict do nothing;
  insert into public.profile_settings (user_id) values (new.id) on conflict do nothing;
  insert into public.player_stats (user_id) values (new.id) on conflict do nothing;
  return new;
end;
$$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Effective tier and limits
-- ---------------------------------------------------------------------------

create or replace function public.effective_tier_id(uid uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select g.tier_id
       from public.tier_grants g
       join public.tiers t on t.id = g.tier_id and t.enabled
      where g.user_id = uid
        and g.revoked_at is null
        and g.starts_at <= now()
        and (g.ends_at is null or g.ends_at > now())
      order by t.rank desc
      limit 1),
    (select t.id from public.tiers t
      where t.default_for = case
        when coalesce((select u.is_anonymous from auth.users u where u.id = uid), true) then 'guest'
        else 'registered' end)
  )
$$;
revoke execute on function public.effective_tier_id(uuid) from public, anon, authenticated;

-- All feature values of a tier, falling back to each feature's default.
create or replace function public.tier_limits(tid uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_object_agg(f.key, coalesce(v.value, f.default_value)), '{}'::jsonb)
  from public.tier_features f
  left join public.tier_feature_values v on v.feature_key = f.key and v.tier_id = tid
$$;
revoke execute on function public.tier_limits(uuid) from public, anon, authenticated;

-- The signed-in player's tier and limits. (Ad-reward perks are merged in a later step.)
create or replace function public.my_tier()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'tier', (select jsonb_build_object('id', t.id, 'key', t.key, 'name', t.name, 'badge', t.badge)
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

-- Owner action: grant a tier for N days (null = forever).
create or replace function public.grant_tier(target_user uuid, tier_key text, days int default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  gid uuid;
begin
  if not public.has_permission('tiers.grant') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if days is not null and days <= 0 then
    raise exception 'days must be positive';
  end if;
  insert into public.tier_grants (user_id, tier_id, source, ends_at, granted_by)
  select target_user, t.id, 'admin',
         case when days is null then null else now() + make_interval(days => days) end,
         (select auth.uid())
    from public.tiers t where t.key = tier_key
  returning id into gid;
  if gid is null then
    raise exception 'unknown tier %', tier_key;
  end if;
  return gid;
end;
$$;
revoke execute on function public.grant_tier(uuid, text, int) from public, anon;

create or replace function public.revoke_tier_grant(grant_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('tiers.grant') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  update public.tier_grants
     set revoked_at = now(), revoked_by = (select auth.uid())
   where id = grant_id and revoked_at is null;
end;
$$;
revoke execute on function public.revoke_tier_grant(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------

alter table public.avatars                enable row level security;
alter table public.profiles               enable row level security;
alter table public.profile_settings       enable row level security;
alter table public.tiers                  enable row level security;
alter table public.tier_features          enable row level security;
alter table public.tier_feature_values    enable row level security;
alter table public.tier_grants            enable row level security;
alter table public.store_products         enable row level security;
alter table public.purchases              enable row level security;
alter table public.player_stats           enable row level security;
alter table public.player_stats_breakdown enable row level security;

create policy avatars_select on public.avatars for select to anon, authenticated
  using (enabled or public.has_permission('settings.manage'));
create policy avatars_write on public.avatars for all to authenticated
  using (public.has_permission('settings.manage')) with check (public.has_permission('settings.manage'));

create policy profiles_select on public.profiles for select to authenticated using (true);
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy profile_settings_select_own on public.profile_settings for select to authenticated
  using (user_id = (select auth.uid()));
create policy profile_settings_update_own on public.profile_settings for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy tiers_select on public.tiers for select to anon, authenticated using (true);
create policy tiers_write on public.tiers for all to authenticated
  using (public.has_permission('tiers.manage')) with check (public.has_permission('tiers.manage'));

create policy tier_features_select on public.tier_features for select to anon, authenticated using (true);
create policy tier_features_write on public.tier_features for all to authenticated
  using (public.has_permission('tiers.manage')) with check (public.has_permission('tiers.manage'));

create policy tier_feature_values_select on public.tier_feature_values for select to anon, authenticated using (true);
create policy tier_feature_values_write on public.tier_feature_values for all to authenticated
  using (public.has_permission('tiers.manage')) with check (public.has_permission('tiers.manage'));

create policy tier_grants_select on public.tier_grants for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('tiers.grant'));
-- Writes only through grant_tier / revoke_tier_grant and the purchase-verifying server function.

create policy store_products_select on public.store_products for select to anon, authenticated
  using (enabled or public.has_permission('pricing.manage'));
create policy store_products_write on public.store_products for all to authenticated
  using (public.has_permission('pricing.manage')) with check (public.has_permission('pricing.manage'));

create policy purchases_select on public.purchases for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('pricing.manage'));
-- Writes only by the purchase-verifying server function (service role).

create policy player_stats_select on public.player_stats for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('stats.view'));
create policy player_stats_breakdown_select on public.player_stats_breakdown for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('stats.view'));
-- Stats are written only by game functions.

create trigger bump_config after insert or update or delete on public.avatars
  for each statement execute function public.bump_config_version();
create trigger bump_config after insert or update or delete on public.tiers
  for each statement execute function public.bump_config_version();
create trigger bump_config after insert or update or delete on public.tier_features
  for each statement execute function public.bump_config_version();
create trigger bump_config after insert or update or delete on public.tier_feature_values
  for each statement execute function public.bump_config_version();
create trigger bump_config after insert or update or delete on public.store_products
  for each statement execute function public.bump_config_version();

create trigger audit after insert or update or delete on public.avatars
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.tiers
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.tier_features
  for each row execute function public.audit_row('key');
create trigger audit after insert or update or delete on public.tier_feature_values
  for each row execute function public.audit_row('tier_id,feature_key');
create trigger audit after insert or update or delete on public.tier_grants
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.store_products
  for each row execute function public.audit_row();
