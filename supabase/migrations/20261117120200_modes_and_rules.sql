-- Game modes are data: a mode combines formats, scoring types, add-ons and
-- lifelines that already exist. All numbers live in the params columns.

create table public.question_formats (
  key        text primary key,
  name       jsonb not null check (name ? 'ar'),
  params     jsonb not null default '{}'::jsonb,
  enabled    boolean not null default true,
  sort       int not null default 0,
  updated_at timestamptz not null default now()
);
comment on column public.question_formats.params is 'Format numbers, e.g. attempts, rank points, cap, per-item points.';

create table public.scoring_types (
  key        text primary key,
  name       jsonb not null check (name ? 'ar'),
  params     jsonb not null default '{}'::jsonb,
  enabled    boolean not null default true,
  sort       int not null default 0,
  updated_at timestamptz not null default now()
);

create table public.rule_addons (
  key         text primary key,
  name        jsonb not null check (name ? 'ar'),
  params      jsonb not null default '{}'::jsonb,
  draw_chance numeric not null default 0.25 check (draw_chance between 0 and 1),
  enabled     boolean not null default true,
  sort        int not null default 0,
  updated_at  timestamptz not null default now()
);

-- Which scoring type / add-on can sit on which format.
create table public.rule_compatibility (
  format_key     text not null references public.question_formats (key) on update cascade on delete cascade,
  component_kind text not null check (component_kind in ('scoring', 'addon')),
  component_key  text not null,
  allowed        boolean not null default true,
  note           jsonb not null default '{}'::jsonb,
  primary key (format_key, component_kind, component_key)
);

create table public.game_modes (
  id              uuid primary key default gen_random_uuid(),
  key             text not null unique,
  name            jsonb not null check (name ? 'ar'),
  description     jsonb not null default '{}'::jsonb,
  icon_path       text,
  delivery        text not null check (delivery in ('all', 'board_turns')),
  team_delivery   text not null check (team_delivery in ('all', 'team_rotation', 'board_turns')),
  rule_mode       text not null check (rule_mode in ('random_draw', 'fixed')),
  separate_bank   boolean not null default false,
  creator_options jsonb not null default '[]'::jsonb check (jsonb_typeof(creator_options) = 'array'),
  params          jsonb not null default '{}'::jsonb,
  enabled         boolean not null default true,
  sort            int not null default 0,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
comment on column public.game_modes.creator_options is 'Room settings the creator may change in this mode.';
comment on column public.game_modes.params is 'Mode-level options, e.g. lifelines per player policy.';

-- What a mode allows: formats, scoring types, add-ons, lifelines.
create table public.mode_components (
  mode_id        uuid not null references public.game_modes (id) on delete cascade,
  component_kind text not null check (component_kind in ('format', 'scoring', 'addon', 'lifeline')),
  component_key  text not null,
  enabled        boolean not null default true,
  draw_weight    numeric not null default 1 check (draw_weight >= 0),
  primary key (mode_id, component_kind, component_key)
);

create table public.board_levels (
  id         uuid primary key default gen_random_uuid(),
  mode_id    uuid not null references public.game_modes (id) on delete cascade,
  level      int not null check (level > 0),
  points     int not null check (points >= 0),
  updated_at timestamptz not null default now(),
  unique (mode_id, level)
);

create table public.lifelines (
  key            text primary key,
  name           jsonb not null check (name ? 'ar'),
  description    jsonb not null default '{}'::jsonb,
  icon_path      text,
  uses_per_match int not null default 1 check (uses_per_match >= 0),
  params         jsonb not null default '{}'::jsonb,
  affects_others boolean not null default false,
  enabled        boolean not null default true,
  sort           int not null default 0,
  updated_at     timestamptz not null default now()
);

create table public.lifeline_formats (
  lifeline_key text not null references public.lifelines (key) on update cascade on delete cascade,
  format_key   text not null references public.question_formats (key) on update cascade on delete cascade,
  primary key (lifeline_key, format_key)
);

-- Keeps mode_components / rule_compatibility keys pointing at real rows.
create or replace function public.check_component_key()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  ok boolean;
begin
  ok := case new.component_kind
    when 'format'   then exists (select 1 from public.question_formats where key = new.component_key)
    when 'scoring'  then exists (select 1 from public.scoring_types where key = new.component_key)
    when 'addon'    then exists (select 1 from public.rule_addons where key = new.component_key)
    when 'lifeline' then exists (select 1 from public.lifelines where key = new.component_key)
  end;
  if not ok then
    raise exception 'unknown % "%"', new.component_kind, new.component_key using errcode = '23503';
  end if;
  return new;
end;
$$;

create trigger check_component before insert or update on public.mode_components
  for each row execute function public.check_component_key();
create trigger check_component before insert or update on public.rule_compatibility
  for each row execute function public.check_component_key();

do $$
declare
  t text;
begin
  foreach t in array array['question_formats', 'scoring_types', 'rule_addons', 'game_modes', 'board_levels', 'lifelines'] loop
    execute format('create trigger %I before update on public.%I for each row execute function public.set_updated_at()', t || '_updated_at', t);
  end loop;

  foreach t in array array['question_formats', 'scoring_types', 'rule_addons', 'rule_compatibility', 'game_modes',
                           'mode_components', 'board_levels', 'lifelines', 'lifeline_formats'] loop
    execute format('create trigger bump_config after insert or update or delete on public.%I for each statement execute function public.bump_config_version()', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to anon, authenticated using (true)', t || '_select', t);
    execute format($p$create policy %I on public.%I for all to authenticated
      using (public.has_permission('game.config')) with check (public.has_permission('game.config'))$p$, t || '_write', t);
  end loop;
end;
$$;

create trigger audit after insert or update or delete on public.question_formats
  for each row execute function public.audit_row('key');
create trigger audit after insert or update or delete on public.scoring_types
  for each row execute function public.audit_row('key');
create trigger audit after insert or update or delete on public.rule_addons
  for each row execute function public.audit_row('key');
create trigger audit after insert or update or delete on public.rule_compatibility
  for each row execute function public.audit_row('format_key,component_kind,component_key');
create trigger audit after insert or update or delete on public.game_modes
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.mode_components
  for each row execute function public.audit_row('mode_id,component_kind,component_key');
create trigger audit after insert or update or delete on public.board_levels
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.lifelines
  for each row execute function public.audit_row('key');
create trigger audit after insert or update or delete on public.lifeline_formats
  for each row execute function public.audit_row('lifeline_key,format_key');
