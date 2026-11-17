-- Question bank: group (تصنيف) → category (فئة) → question.
-- Players can read groups and categories, never questions or answers:
-- game functions hand them a question without its answer.

create table public.question_groups (
  id         uuid primary key default gen_random_uuid(),
  name       jsonb not null check (name ? 'ar'),
  icon_path  text,
  mode_id    uuid references public.game_modes (id) on delete cascade,
  enabled    boolean not null default true,
  sort       int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on column public.question_groups.mode_id is 'null = shared by all modes; set = belongs to a mode with a separate bank.';

create table public.question_categories (
  id         uuid primary key default gen_random_uuid(),
  group_id   uuid not null references public.question_groups (id) on delete cascade,
  name       jsonb not null check (name ? 'ar'),
  icon_path  text,
  enabled    boolean not null default true,
  sort       int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index question_categories_group_idx on public.question_categories (group_id);

create table public.media (
  id          uuid primary key default gen_random_uuid(),
  kind        text not null check (kind in ('image', 'video', 'emoji')),
  file_path   text,
  emoji_text  text,
  duration_ms int check (duration_ms >= 0),
  size_bytes  bigint check (size_bytes >= 0),
  width       int,
  height      int,
  uploaded_by uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  check ((kind = 'emoji') = (emoji_text is not null)),
  check ((kind <> 'emoji') = (file_path is not null))
);

create table public.questions (
  id             uuid primary key default gen_random_uuid(),
  category_id    uuid not null references public.question_categories (id) on delete restrict,
  format_key     text not null references public.question_formats (key) on update cascade,
  level          int not null default 1 check (level > 0),
  prompt         text not null check (length(btrim(prompt)) > 0),
  media_id       uuid references public.media (id) on delete set null,
  media_note     text,
  status         text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'disabled')),
  created_by     uuid references auth.users (id) on delete set null,
  reviewed_by    uuid references auth.users (id) on delete set null,
  reviewed_at    timestamptz,
  times_used     int not null default 0 check (times_used >= 0),
  times_answered int not null default 0 check (times_answered >= 0),
  times_correct  int not null default 0 check (times_correct >= 0),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
comment on column public.questions.media_note is 'What image/video is still needed, for the owner to upload.';
create index questions_pick_idx on public.questions (category_id, format_key, level) where status = 'approved';
create index questions_status_idx on public.questions (status, created_at);

create table public.question_answers (
  id                 uuid primary key default gen_random_uuid(),
  question_id        uuid not null references public.questions (id) on delete cascade,
  position           int not null default 1 check (position > 0),
  text               text not null check (length(btrim(text)) > 0),
  is_correct         boolean not null default true,
  aliases            text[] not null default '{}',
  normalized         text generated always as (public.normalize_ar(text)) stored,
  normalized_aliases text[] generated always as (public.normalize_ar_array(aliases)) stored,
  unique (question_id, position)
);
comment on column public.question_answers.position is 'Top-ten rank (1 = most common), order position, or option slot.';
create index question_answers_question_idx on public.question_answers (question_id);

create table public.question_modes (
  question_id uuid not null references public.questions (id) on delete cascade,
  mode_id     uuid not null references public.game_modes (id) on delete cascade,
  primary key (question_id, mode_id)
);
create index question_modes_mode_idx on public.question_modes (mode_id);

do $$
declare
  t text;
begin
  foreach t in array array['question_groups', 'question_categories', 'questions'] loop
    execute format('create trigger %I before update on public.%I for each row execute function public.set_updated_at()', t || '_updated_at', t);
  end loop;
end;
$$;

-- Status rules: writers create pending questions and may edit them while
-- pending; only reviewers approve, reject or disable. A question already used
-- in a match is disabled, never deleted, so statistics stay intact.
create or replace function public.guard_question()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  reviewer boolean := public.has_permission('questions.review');
begin
  if (select auth.uid()) is null then
    return coalesce(new, old);  -- server jobs
  end if;

  if tg_op = 'INSERT' then
    new.created_by := (select auth.uid());
    if not reviewer then
      new.status := 'pending';
    end if;
    new.times_used := 0;
    new.times_answered := 0;
    new.times_correct := 0;
  elsif tg_op = 'UPDATE' then
    if new.status is distinct from old.status then
      if not reviewer then
        raise exception 'only reviewers can change question status' using errcode = '42501';
      end if;
      new.reviewed_by := (select auth.uid());
      new.reviewed_at := now();
    end if;
    if not reviewer and old.status <> 'pending' then
      raise exception 'only pending questions can be edited without review permission' using errcode = '42501';
    end if;
    new.created_by := old.created_by;
    new.times_used := old.times_used;
    new.times_answered := old.times_answered;
    new.times_correct := old.times_correct;
  elsif tg_op = 'DELETE' then
    if old.times_used > 0 then
      raise exception 'question has been played; disable it instead' using errcode = '23503';
    end if;
    return old;
  end if;
  return new;
end;
$$;

create trigger guard_question before insert or update or delete on public.questions
  for each row execute function public.guard_question();

-- Copies a category with its questions, answers and mode links (status kept).
create or replace function public.copy_category(source_id uuid, target_group_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_cat uuid;
  q record;
  new_q uuid;
begin
  if not public.has_permission('bank.manage') then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  insert into public.question_categories (group_id, name, icon_path, enabled, sort)
  select target_group_id, name, icon_path, enabled, sort from public.question_categories where id = source_id
  returning id into new_cat;
  if new_cat is null then
    raise exception 'category % not found', source_id;
  end if;

  for q in select * from public.questions where category_id = source_id loop
    insert into public.questions (category_id, format_key, level, prompt, media_id, media_note, status)
    values (new_cat, q.format_key, q.level, q.prompt, q.media_id, q.media_note, q.status)
    returning id into new_q;
    insert into public.question_answers (question_id, position, text, is_correct, aliases)
    select new_q, position, text, is_correct, aliases from public.question_answers where question_id = q.id;
    insert into public.question_modes (question_id, mode_id)
    select new_q, mode_id from public.question_modes where question_id = q.id;
  end loop;

  return new_cat;
end;
$$;
revoke execute on function public.copy_category(uuid, uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------

alter table public.question_groups     enable row level security;
alter table public.question_categories enable row level security;
alter table public.media               enable row level security;
alter table public.questions           enable row level security;
alter table public.question_answers    enable row level security;
alter table public.question_modes      enable row level security;

create policy question_groups_select on public.question_groups for select to anon, authenticated
  using (enabled or public.has_permission('bank.manage'));
create policy question_groups_write on public.question_groups for all to authenticated
  using (public.has_permission('bank.manage')) with check (public.has_permission('bank.manage'));

create policy question_categories_select on public.question_categories for select to anon, authenticated
  using (enabled or public.has_permission('bank.manage'));
create policy question_categories_write on public.question_categories for all to authenticated
  using (public.has_permission('bank.manage')) with check (public.has_permission('bank.manage'));

create policy media_select on public.media for select to authenticated
  using (public.has_permission('questions.write') or public.has_permission('questions.review') or public.has_permission('media.upload'));
create policy media_insert on public.media for insert to authenticated
  with check (public.has_permission('media.upload'));
create policy media_update on public.media for update to authenticated
  using (public.has_permission('media.upload')) with check (public.has_permission('media.upload'));
create policy media_delete on public.media for delete to authenticated
  using (public.has_permission('questions.review'));

create policy questions_select on public.questions for select to authenticated
  using (public.has_permission('questions.review') or public.has_permission('questions.write'));
create policy questions_insert on public.questions for insert to authenticated
  with check (public.has_permission('questions.write') or public.has_permission('questions.review'));
create policy questions_update on public.questions for update to authenticated
  using (public.has_permission('questions.review')
         or (public.has_permission('questions.write') and status = 'pending'))
  with check (public.has_permission('questions.review') or public.has_permission('questions.write'));
create policy questions_delete on public.questions for delete to authenticated
  using (public.has_permission('questions.review'));

-- Answers and mode links follow their question's rules.
create policy question_answers_select on public.question_answers for select to authenticated
  using (public.has_permission('questions.review') or public.has_permission('questions.write'));
create policy question_answers_write on public.question_answers for all to authenticated
  using (public.has_permission('questions.review')
         or (public.has_permission('questions.write')
             and exists (select 1 from public.questions q where q.id = question_id and q.status = 'pending')))
  with check (public.has_permission('questions.review')
         or (public.has_permission('questions.write')
             and exists (select 1 from public.questions q where q.id = question_id and q.status = 'pending')));

create policy question_modes_select on public.question_modes for select to authenticated
  using (public.has_permission('questions.review') or public.has_permission('questions.write'));
create policy question_modes_write on public.question_modes for all to authenticated
  using (public.has_permission('questions.review')
         or (public.has_permission('questions.write')
             and exists (select 1 from public.questions q where q.id = question_id and q.status = 'pending')))
  with check (public.has_permission('questions.review')
         or (public.has_permission('questions.write')
             and exists (select 1 from public.questions q where q.id = question_id and q.status = 'pending')));

create trigger audit after insert or update or delete on public.question_groups
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.question_categories
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.media
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.questions
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.question_answers
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.question_modes
  for each row execute function public.audit_row('question_id,mode_id');

-- ---------------------------------------------------------------------------
-- Storage buckets
-- question-media: question images/video (public read, random file names).
-- app-assets: icons, avatars, sounds.
-- Size limits are enforced by the dashboard upload step from app_settings.
-- ---------------------------------------------------------------------------

insert into storage.buckets (id, name, public)
values ('question-media', 'question-media', true), ('app-assets', 'app-assets', true)
on conflict (id) do nothing;

create policy question_media_write on storage.objects for insert to authenticated
  with check (bucket_id = 'question-media' and public.has_permission('media.upload'));
create policy question_media_update on storage.objects for update to authenticated
  using (bucket_id = 'question-media' and public.has_permission('media.upload'));
create policy question_media_delete on storage.objects for delete to authenticated
  using (bucket_id = 'question-media' and public.has_permission('questions.review'));

create policy app_assets_write on storage.objects for insert to authenticated
  with check (bucket_id = 'app-assets' and public.has_permission('settings.manage'));
create policy app_assets_update on storage.objects for update to authenticated
  using (bucket_id = 'app-assets' and public.has_permission('settings.manage'));
create policy app_assets_delete on storage.objects for delete to authenticated
  using (bucket_id = 'app-assets' and public.has_permission('settings.manage'));
