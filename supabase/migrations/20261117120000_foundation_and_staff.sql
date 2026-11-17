-- Foundation: helper functions, staff roles & permissions, audit log.
-- Every permission check in later migrations goes through public.has_permission().

create extension if not exists pg_trgm with schema extensions;

-- ---------------------------------------------------------------------------
-- Generic helpers
-- ---------------------------------------------------------------------------

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- Normalises Arabic text for answer matching:
-- strips diacritics and tatweel, unifies alef / taa marbuta / alef maqsura /
-- hamza carriers, converts Arabic-Indic digits, drops the definite article
-- "ال" at word start, lower-cases Latin and collapses whitespace.
create or replace function public.normalize_ar(input text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select nullif(btrim(regexp_replace(
    regexp_replace(
      ' ' || translate(
        lower(regexp_replace(coalesce(input, ''), '[ً-ْٰـ]', '', 'g')),
        'أإآٱةىؤئ٠١٢٣٤٥٦٧٨٩',
        'ااااهيوي0123456789'
      ),
      '\s+ال', ' ', 'g'
    ),
    '\s+', ' ', 'g'
  )), '')
$$;

create or replace function public.normalize_ar_array(input text[])
returns text[]
language sql
immutable
parallel safe
set search_path = ''
as $$
  select coalesce(array_agg(public.normalize_ar(x)) filter (where public.normalize_ar(x) is not null), '{}')
  from unnest(coalesce(input, '{}')) as x
$$;

-- ---------------------------------------------------------------------------
-- Owners, permissions, roles
-- ---------------------------------------------------------------------------

create table public.app_owners (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
comment on table public.app_owners is 'App owners. Owners hold every permission. First owner is inserted once by hand, never from git.';

create table public.permissions (
  key            text primary key,
  description    jsonb not null default '{}'::jsonb,
  owner_default  boolean not null default false,
  sort           int not null default 0
);
comment on table public.permissions is 'Fixed list of permissions. owner_default = only the owner has it unless explicitly added to a role.';

create table public.staff_roles (
  id          uuid primary key default gen_random_uuid(),
  name        jsonb not null check (name ? 'ar'),
  description jsonb not null default '{}'::jsonb,
  show_badge  boolean not null default false,
  badge       jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.role_permissions (
  role_id        uuid not null references public.staff_roles (id) on delete cascade,
  permission_key text not null references public.permissions (key) on delete cascade,
  primary key (role_id, permission_key)
);

create table public.staff_members (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users (id) on delete cascade,
  role_id     uuid not null references public.staff_roles (id) on delete cascade,
  assigned_by uuid references auth.users (id) on delete set null,
  assigned_at timestamptz not null default now(),
  revoked_at  timestamptz,
  revoked_by  uuid references auth.users (id) on delete set null
);
create unique index staff_members_active_uq on public.staff_members (user_id, role_id) where revoked_at is null;
create index staff_members_user_idx on public.staff_members (user_id) where revoked_at is null;

create trigger staff_roles_updated_at before update on public.staff_roles
  for each row execute function public.set_updated_at();

create or replace function public.is_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.app_owners where user_id = (select auth.uid()))
$$;

create or replace function public.has_permission(perm text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) is not null and (
    exists (select 1 from public.app_owners where user_id = (select auth.uid()))
    or exists (
      select 1
      from public.staff_members sm
      join public.role_permissions rp on rp.role_id = sm.role_id
      where sm.user_id = (select auth.uid())
        and sm.revoked_at is null
        and rp.permission_key = perm
    )
  )
$$;

-- Permissions the signed-in user holds (the dashboard uses it to show sections).
create or replace function public.my_permissions()
returns setof text
language sql
stable
security definer
set search_path = ''
as $$
  select p.key from public.permissions p where public.has_permission(p.key)
$$;

-- ---------------------------------------------------------------------------
-- Audit log (written only by trigger; never edited or deleted)
-- ---------------------------------------------------------------------------

create table public.audit_log (
  id          bigint generated always as identity primary key,
  actor_id    uuid references auth.users (id) on delete set null,
  action      text not null check (action in ('INSERT', 'UPDATE', 'DELETE', 'REVERT')),
  table_name  text not null,
  row_pk      jsonb not null,
  before      jsonb,
  after       jsonb,
  at          timestamptz not null default now(),
  reverted_by uuid references auth.users (id) on delete set null,
  reverted_at timestamptz
);
create index audit_log_at_idx on public.audit_log (at desc);
create index audit_log_actor_idx on public.audit_log (actor_id, at desc);
create index audit_log_table_idx on public.audit_log (table_name, at desc);

-- Logs changes made by a signed-in user (dashboard / moderators).
-- Changes made by server jobs (no auth.uid()) are not logged.
-- TG_ARGV[0] = comma-separated primary key columns (default 'id').
create or replace function public.audit_row()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  pk_cols text[] := string_to_array(coalesce(tg_argv[0], 'id'), ',');
  src jsonb := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  pk jsonb := '{}'::jsonb;
  c text;
begin
  if (select auth.uid()) is null or current_setting('app.skip_audit', true) = 'on' then
    return coalesce(new, old);
  end if;
  foreach c in array pk_cols loop
    pk := pk || jsonb_build_object(c, src -> c);
  end loop;
  insert into public.audit_log (actor_id, action, table_name, row_pk, before, after)
  values (
    (select auth.uid()),
    tg_op,
    tg_table_name,
    pk,
    case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end,
    case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end
  );
  return coalesce(new, old);
end;
$$;

-- Owner-only: put a row back the way it was before a logged change.
create or replace function public.revert_audit(entry_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  e public.audit_log;
  where_sql text;
  cols text;
begin
  if not public.is_owner() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into e from public.audit_log where id = entry_id for update;
  if not found then
    raise exception 'audit entry % not found', entry_id;
  end if;
  if e.reverted_at is not null then
    raise exception 'audit entry % already reverted', entry_id;
  end if;

  select string_agg(format('%I = %L', k, v), ' and ')
    into where_sql
    from jsonb_each_text(e.row_pk) as t(k, v);

  -- The revert is logged once below as REVERT, not again by the row trigger.
  perform set_config('app.skip_audit', 'on', true);

  if e.action = 'INSERT' then
    execute format('delete from public.%I where %s', e.table_name, where_sql);
  elsif e.action = 'UPDATE' then
    select string_agg(format('%I', k), ', ') into cols from jsonb_object_keys(e.before) as k;
    execute format(
      'update public.%I t set (%s) = (select %s from jsonb_populate_record(t, %L::jsonb) r) where %s',
      e.table_name, cols,
      (select string_agg(format('r.%I', k), ', ') from jsonb_object_keys(e.before) as k),
      e.before, where_sql
    );
  elsif e.action = 'DELETE' then
    execute format(
      'insert into public.%I select * from jsonb_populate_record(null::public.%I, %L::jsonb)',
      e.table_name, e.table_name, e.before
    );
  else
    raise exception 'cannot revert a % entry', e.action;
  end if;

  perform set_config('app.skip_audit', 'off', true);

  update public.audit_log set reverted_by = (select auth.uid()), reverted_at = now() where id = entry_id;
  insert into public.audit_log (actor_id, action, table_name, row_pk, before, after)
  values ((select auth.uid()), 'REVERT', e.table_name, e.row_pk, e.after, e.before);
end;
$$;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------

alter table public.app_owners       enable row level security;
alter table public.permissions      enable row level security;
alter table public.staff_roles      enable row level security;
alter table public.role_permissions enable row level security;
alter table public.staff_members    enable row level security;
alter table public.audit_log        enable row level security;

create policy app_owners_select on public.app_owners for select to authenticated
  using (public.is_owner());
create policy app_owners_write on public.app_owners for all to authenticated
  using (public.is_owner()) with check (public.is_owner());

create policy permissions_select on public.permissions for select to authenticated
  using (public.has_permission('staff.manage'));

-- Role names and badges are public (badges show next to moderator names in chat).
create policy staff_roles_select on public.staff_roles for select to anon, authenticated using (true);
create policy staff_roles_write on public.staff_roles for all to authenticated
  using (public.has_permission('staff.manage')) with check (public.has_permission('staff.manage'));

create policy role_permissions_select on public.role_permissions for select to authenticated
  using (public.has_permission('staff.manage'));
create policy role_permissions_write on public.role_permissions for all to authenticated
  using (public.has_permission('staff.manage')) with check (public.has_permission('staff.manage'));

create policy staff_members_select on public.staff_members for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('staff.manage'));
create policy staff_members_write on public.staff_members for all to authenticated
  using (public.has_permission('staff.manage')) with check (public.has_permission('staff.manage'));

create policy audit_log_select on public.audit_log for select to authenticated
  using (public.has_permission('audit.view'));
-- No insert/update/delete policies: only the security-definer trigger writes it.

create trigger audit after insert or update or delete on public.app_owners
  for each row execute function public.audit_row('user_id');
create trigger audit after insert or update or delete on public.staff_roles
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.role_permissions
  for each row execute function public.audit_row('role_id,permission_key');
create trigger audit after insert or update or delete on public.staff_members
  for each row execute function public.audit_row();

revoke execute on function public.revert_audit(bigint) from public, anon;
