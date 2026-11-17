-- Settings, UI texts, transition screens, sounds, forced-update versions.
-- The app caches all of it and re-downloads only when config_version changes.

create table public.config_version (
  id         boolean primary key default true check (id),
  version    bigint not null default 1,
  updated_at timestamptz not null default now()
);
insert into public.config_version default values;

create or replace function public.bump_config_version()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.config_version set version = version + 1, updated_at = now();
  return null;
end;
$$;

create table public.app_settings (
  key         text primary key check (key ~ '^[a-z0-9_]+(\.[a-z0-9_]+)+$'),
  value       jsonb not null,
  value_type  text not null check (value_type in ('int', 'number', 'bool', 'text', 'json')),
  section     text not null,
  description jsonb not null default '{}'::jsonb,
  is_public   boolean not null default true,
  updated_at  timestamptz not null default now(),
  updated_by  uuid references auth.users (id) on delete set null,
  constraint app_settings_value_matches_type check (
    case value_type
      when 'int' then case when jsonb_typeof(value) = 'number'
        then (value::text)::numeric = trunc((value::text)::numeric) and (value::text)::numeric >= 0
        else false end
      when 'number' then case when jsonb_typeof(value) = 'number'
        then (value::text)::numeric >= 0
        else false end
      when 'bool'   then jsonb_typeof(value) = 'boolean'
      when 'text'   then jsonb_typeof(value) = 'string'
      else true
    end
  )
);
comment on column public.app_settings.is_public is 'false = read only by server functions and staff (e.g. anti-spam thresholds).';

create table public.ui_texts (
  key        text not null check (key ~ '^[a-z0-9_]+(\.[a-z0-9_]+)+$'),
  locale     text not null default 'ar' check (locale ~ '^[a-z]{2}$'),
  value      text not null,
  note       text,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users (id) on delete set null,
  primary key (key, locale)
);

create table public.sounds (
  key        text primary key,
  file_path  text,
  enabled    boolean not null default true,
  updated_at timestamptz not null default now()
);

create table public.transition_screens (
  key         text primary key,
  enabled     boolean not null default true,
  text_key    text,
  duration_ms int not null default 1500 check (duration_ms >= 0),
  animation   text not null default 'fade',
  sound_key   text references public.sounds (key) on delete set null,
  sort        int not null default 0,
  updated_at  timestamptz not null default now()
);

create table public.app_versions (
  platform       text primary key check (platform in ('android', 'ios', 'web')),
  min_version    text not null check (min_version ~ '^\d+\.\d+\.\d+$'),
  latest_version text not null check (latest_version ~ '^\d+\.\d+\.\d+$'),
  store_url      text,
  updated_at     timestamptz not null default now()
);

create trigger app_settings_updated_at before update on public.app_settings
  for each row execute function public.set_updated_at();
create trigger ui_texts_updated_at before update on public.ui_texts
  for each row execute function public.set_updated_at();
create trigger sounds_updated_at before update on public.sounds
  for each row execute function public.set_updated_at();
create trigger transition_screens_updated_at before update on public.transition_screens
  for each row execute function public.set_updated_at();
create trigger app_versions_updated_at before update on public.app_versions
  for each row execute function public.set_updated_at();

create trigger bump_config after insert or update or delete on public.app_settings
  for each statement execute function public.bump_config_version();
create trigger bump_config after insert or update or delete on public.ui_texts
  for each statement execute function public.bump_config_version();
create trigger bump_config after insert or update or delete on public.sounds
  for each statement execute function public.bump_config_version();
create trigger bump_config after insert or update or delete on public.transition_screens
  for each statement execute function public.bump_config_version();

create trigger audit after insert or update or delete on public.app_settings
  for each row execute function public.audit_row('key');
create trigger audit after insert or update or delete on public.ui_texts
  for each row execute function public.audit_row('key,locale');
create trigger audit after insert or update or delete on public.sounds
  for each row execute function public.audit_row('key');
create trigger audit after insert or update or delete on public.transition_screens
  for each row execute function public.audit_row('key');
create trigger audit after insert or update or delete on public.app_versions
  for each row execute function public.audit_row('platform');

-- Reads a setting inside server functions; raises if it is missing so a
-- forgotten setting is caught instead of silently using a default.
create or replace function public.setting(setting_key text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v jsonb;
begin
  select value into v from public.app_settings where key = setting_key;
  if v is null then
    raise exception 'missing setting %', setting_key;
  end if;
  return v;
end;
$$;
revoke execute on function public.setting(text) from public, anon, authenticated;

alter table public.config_version     enable row level security;
alter table public.app_settings       enable row level security;
alter table public.ui_texts           enable row level security;
alter table public.sounds             enable row level security;
alter table public.transition_screens enable row level security;
alter table public.app_versions       enable row level security;

create policy config_version_select on public.config_version for select to anon, authenticated using (true);

create policy app_settings_select on public.app_settings for select to anon, authenticated
  using (is_public or public.has_permission('settings.manage'));
create policy app_settings_write on public.app_settings for all to authenticated
  using (public.has_permission('settings.manage')) with check (public.has_permission('settings.manage'));

create policy ui_texts_select on public.ui_texts for select to anon, authenticated using (true);
create policy ui_texts_write on public.ui_texts for all to authenticated
  using (public.has_permission('texts.manage')) with check (public.has_permission('texts.manage'));

create policy sounds_select on public.sounds for select to anon, authenticated using (true);
create policy sounds_write on public.sounds for all to authenticated
  using (public.has_permission('settings.manage')) with check (public.has_permission('settings.manage'));

create policy transition_screens_select on public.transition_screens for select to anon, authenticated using (true);
create policy transition_screens_write on public.transition_screens for all to authenticated
  using (public.has_permission('game.config')) with check (public.has_permission('game.config'));

create policy app_versions_select on public.app_versions for select to anon, authenticated using (true);
create policy app_versions_write on public.app_versions for all to authenticated
  using (public.has_permission('settings.manage')) with check (public.has_permission('settings.manage'));
