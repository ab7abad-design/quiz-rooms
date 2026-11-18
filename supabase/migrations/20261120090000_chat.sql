-- Step 18 (chat): room chat with preset texts (gold-exclusive presets),
-- one public free-text chat (guests read only) with word filter, rate
-- limit, duplicate block, reports, personal mutes and moderator bans.
-- Messages reach clients over realtime broadcasts; history is readable.

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('chat.history_limit', '50', 'int', 'chat', '{"ar": "عدد رسائل الدردشة العامة المحمّلة عند الفتح"}', true),
  ('chat.room_history_limit', '100', 'int', 'chat', '{"ar": "عدد رسائل دردشة الغرفة المحفوظة المعروضة"}', true),
  ('chat.room_min_interval_ms', '1500', 'int', 'chat', '{"ar": "أقل فاصل بين رسالتين في دردشة الغرفة"}', false),
  ('chat.bubble_ms', '4000', 'int', 'chat', '{"ar": "مدة ظهور فقاعة الرسالة فوق اللاعب"}', true),
  ('chat.mute_default_minutes', '60', 'int', 'chat', '{"ar": "مدة الكتم الافتراضية للمشرف"}', true)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------
create table public.chat_presets (
  id         uuid primary key default gen_random_uuid(),
  text       jsonb not null check (text ? 'ar'),
  exclusive  boolean not null default false,
  enabled    boolean not null default true,
  sort       int not null default 0,
  updated_at timestamptz not null default now()
);
comment on column public.chat_presets.exclusive is
  'Usable only by tiers whose exclusive_chat feature is on (gold by default).';

create table public.room_messages (
  id         bigint generated always as identity primary key,
  room_id    uuid not null references public.rooms (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  preset_id  uuid not null references public.chat_presets (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index room_messages_room_idx on public.room_messages (room_id, id desc);

create table public.public_messages (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  body       text not null check (length(btrim(body)) > 0),
  created_at timestamptz not null default now(),
  deleted_at timestamptz,
  deleted_by uuid references auth.users (id) on delete set null
);
create index public_messages_recent_idx on public.public_messages (id desc) where deleted_at is null;
create index public_messages_user_idx on public.public_messages (user_id, created_at desc);

create table public.banned_words (
  id         uuid primary key default gen_random_uuid(),
  word       text not null,
  normalized text generated always as (public.normalize_ar(word)) stored,
  action     text not null default 'reject' check (action in ('reject', 'mask')),
  created_at timestamptz not null default now(),
  unique (word)
);

create table public.chat_reports (
  id          uuid primary key default gen_random_uuid(),
  message_id  bigint not null references public.public_messages (id) on delete cascade,
  reporter_id uuid not null references auth.users (id) on delete cascade,
  reason      text,
  status      text not null default 'open' check (status in ('open', 'dismissed', 'actioned')),
  handled_by  uuid references auth.users (id) on delete set null,
  handled_at  timestamptz,
  created_at  timestamptz not null default now(),
  unique (message_id, reporter_id)
);
create index chat_reports_open_idx on public.chat_reports (created_at) where status = 'open';

-- A player's personal mute list (hides their public and room messages).
create table public.user_mutes (
  user_id    uuid not null references auth.users (id) on delete cascade,
  muted_id   uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, muted_id),
  check (user_id <> muted_id)
);

-- Moderator actions: mute = cannot write in public chat; ban = cannot
-- write anywhere or read the public chat. until null = permanent.
create table public.chat_bans (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  kind       text not null check (kind in ('mute', 'ban')),
  reason     text,
  until      timestamptz,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  lifted_at  timestamptz,
  lifted_by  uuid references auth.users (id) on delete set null
);
create index chat_bans_user_idx on public.chat_bans (user_id) where lifted_at is null;

create trigger chat_presets_updated_at before update on public.chat_presets
  for each row execute function public.set_updated_at();
create trigger bump_config after insert or update or delete on public.chat_presets
  for each statement execute function public.bump_config_version();

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
create or replace function public.chat_restriction(uid uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select kind from public.chat_bans
   where user_id = uid and lifted_at is null and (until is null or until > now())
   order by case kind when 'ban' then 0 else 1 end
   limit 1
$$;
revoke execute on function public.chat_restriction(uuid) from public, anon, authenticated;

-- The chat badge of a staff member (null when none or badges are off).
create or replace function public.staff_badge(uid uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case when (public.setting('staff.show_badges') #>> '{}')::boolean then
    (select r.badge from public.staff_members m join public.staff_roles r on r.id = m.role_id
      where m.user_id = uid and m.revoked_at is null and r.show_badge
      order by m.assigned_at limit 1)
  end
$$;
revoke execute on function public.staff_badge(uuid) from public, anon, authenticated;

-- What one public message looks like on the wire.
create or replace function public.public_message_json(m public.public_messages)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', m.id, 'user_id', m.user_id, 'body', m.body, 'created_at', m.created_at,
    'name', (select display_name from public.profiles where id = m.user_id),
    'avatar_id', (select avatar_id from public.profiles where id = m.user_id),
    'photo', (select custom_avatar_path from public.profiles where id = m.user_id),
    'badge', public.staff_badge(m.user_id))
$$;
revoke execute on function public.public_message_json(public.public_messages) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Room chat
-- ---------------------------------------------------------------------------
create or replace function public.send_room_message(room uuid, preset uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  p public.chat_presets;
  msg public.room_messages;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  if public.chat_restriction(uid) = 'ban' then perform public.room_error('chat_banned'); end if;
  select * into p from public.chat_presets where id = preset and enabled;
  if not found then perform public.room_error('bad_preset'); end if;
  if p.exclusive and not public.user_flag(uid, 'exclusive_chat') and not public.has_permission('game.test_mode') then
    perform public.room_error('exclusive_preset');
  end if;
  if exists (select 1 from public.room_messages
              where room_id = room and user_id = uid
                and created_at > now() - make_interval(secs => public.setting_int('chat.room_min_interval_ms') / 1000.0)) then
    perform public.room_error('too_fast');
  end if;
  insert into public.room_messages (room_id, user_id, preset_id) values (room, uid, preset) returning * into msg;
  perform realtime.send(
    jsonb_build_object('id', msg.id, 'user_id', uid, 'preset_id', preset, 'created_at', msg.created_at),
    'chat', 'room:' || room, true);
end;
$$;
revoke execute on function public.send_room_message(uuid, uuid) from public, anon;

create or replace function public.room_chat_history(room uuid)
returns table (id bigint, user_id uuid, preset_id uuid, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  return query
    select * from (select m.id, m.user_id, m.preset_id, m.created_at from public.room_messages m
                    where m.room_id = room order by m.id desc
                    limit public.setting_int('chat.room_history_limit')) recent
    order by 1;
end;
$$;
revoke execute on function public.room_chat_history(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- Public chat
-- ---------------------------------------------------------------------------
create or replace function public.send_public_message(body text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  text_in text := btrim(regexp_replace(coalesce(body, ''), '\s+', ' ', 'g'));
  normalized text;
  w record;
  msg public.public_messages;
begin
  if not public.user_flag(uid, 'public_chat_write') then perform public.room_error('guests_read_only'); end if;
  if public.chat_restriction(uid) is not null then perform public.room_error('chat_muted'); end if;
  if (select display_name from public.profiles where id = uid) is null then
    perform public.room_error('name_required');
  end if;
  if text_in = '' or char_length(text_in) > public.setting_int('chat.max_length') then
    perform public.room_error('bad_length');
  end if;
  if exists (select 1 from public.public_messages
              where user_id = uid
                and created_at > now() - make_interval(secs => public.setting_int('chat.min_interval_ms') / 1000.0)) then
    perform public.room_error('too_fast');
  end if;
  if exists (select 1 from public.public_messages
              where user_id = uid and public.normalize_ar(public_messages.body) = public.normalize_ar(text_in)
                and created_at > now() - make_interval(secs => public.setting_int('chat.duplicate_window_ms') / 1000.0)) then
    perform public.room_error('duplicate');
  end if;

  -- Banned words: compared after Arabic normalisation, as whole words.
  normalized := ' ' || public.normalize_ar(text_in) || ' ';
  for w in select word, public.banned_words.normalized as n, action from public.banned_words loop
    if normalized like '% ' || w.n || ' %' then
      if w.action = 'reject' then perform public.room_error('blocked_word'); end if;
      -- Escape regex characters so the word is matched literally.
      text_in := regexp_replace(text_in,
        regexp_replace(w.word, '([.^$*+?()\[\]{}|\\])', '\\\1', 'g'),
        repeat('*', char_length(w.word)), 'gi');
    end if;
  end loop;

  insert into public.public_messages (user_id, body) values (uid, text_in) returning * into msg;
  perform realtime.send(public.public_message_json(msg), 'message', 'public-chat', true);
  return msg.id;
end;
$$;
revoke execute on function public.send_public_message(text) from public, anon;

create or replace function public.public_chat_history()
returns setof jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if public.require_uid() is null or public.chat_restriction((select auth.uid())) = 'ban' then
    return;
  end if;
  return query
    select public.public_message_json(m) from (
      select * from public.public_messages where deleted_at is null
       order by id desc limit public.setting_int('chat.history_limit')) m
    order by m.id;
end;
$$;
revoke execute on function public.public_chat_history() from public, anon;

create or replace function public.report_message(message bigint, reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare uid uuid := public.require_uid();
begin
  if not exists (select 1 from public.public_messages where id = message and deleted_at is null) then
    perform public.room_error('message_gone');
  end if;
  insert into public.chat_reports (message_id, reporter_id, reason)
  values (message, uid, nullif(btrim(coalesce(reason, '')), ''))
  on conflict (message_id, reporter_id) do nothing;
end;
$$;
revoke execute on function public.report_message(bigint, text) from public, anon;

-- ---------------------------------------------------------------------------
-- Moderation
-- ---------------------------------------------------------------------------
create or replace function public.mod_delete_message(message bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('chat.moderate') then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.public_messages set deleted_at = now(), deleted_by = (select auth.uid())
   where id = message and deleted_at is null;
  update public.chat_reports set status = 'actioned', handled_by = (select auth.uid()), handled_at = now()
   where message_id = message and status = 'open';
  perform realtime.send(jsonb_build_object('id', message), 'deleted', 'public-chat', true);
end;
$$;
revoke execute on function public.mod_delete_message(bigint) from public, anon;

create or replace function public.mod_restrict_user(target uuid, kind text, minutes int default null, reason text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare bid uuid;
begin
  if not public.has_permission('chat.moderate') then raise exception 'not allowed' using errcode = '42501'; end if;
  if kind not in ('mute', 'ban') then perform public.room_error('bad_kind'); end if;
  if minutes is not null and minutes <= 0 then perform public.room_error('bad_minutes'); end if;
  insert into public.chat_bans (user_id, kind, reason, until, created_by)
  values (target, kind, nullif(btrim(coalesce(reason, '')), ''),
          case when minutes is null then null else now() + make_interval(mins => minutes) end,
          (select auth.uid()))
  returning id into bid;
  return bid;
end;
$$;
revoke execute on function public.mod_restrict_user(uuid, text, int, text) from public, anon;

create or replace function public.mod_lift_restriction(restriction uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('chat.moderate') then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.chat_bans set lifted_at = now(), lifted_by = (select auth.uid())
   where id = restriction and lifted_at is null;
end;
$$;
revoke execute on function public.mod_lift_restriction(uuid) from public, anon;

create or replace function public.mod_dismiss_report(report uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('chat.moderate') then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.chat_reports set status = 'dismissed', handled_by = (select auth.uid()), handled_at = now()
   where id = report and status = 'open';
end;
$$;
revoke execute on function public.mod_dismiss_report(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------
alter table public.chat_presets    enable row level security;
alter table public.room_messages   enable row level security;
alter table public.public_messages enable row level security;
alter table public.banned_words    enable row level security;
alter table public.chat_reports    enable row level security;
alter table public.user_mutes      enable row level security;
alter table public.chat_bans       enable row level security;

create policy chat_presets_select on public.chat_presets for select to anon, authenticated
  using (enabled or public.has_permission('chat.config'));
create policy chat_presets_insert on public.chat_presets for insert to authenticated
  with check (public.has_permission('chat.config'));
create policy chat_presets_update on public.chat_presets for update to authenticated
  using (public.has_permission('chat.config')) with check (public.has_permission('chat.config'));
create policy chat_presets_delete on public.chat_presets for delete to authenticated
  using (public.has_permission('chat.config'));

create policy room_messages_select on public.room_messages for select to authenticated
  using (public.room_member(room_id) or public.has_permission('rooms.moderate'));

create policy public_messages_select on public.public_messages for select to authenticated
  using (public.has_permission('chat.moderate'));

create policy banned_words_select on public.banned_words for select to authenticated
  using (public.has_permission('chat.config'));
create policy banned_words_insert on public.banned_words for insert to authenticated
  with check (public.has_permission('chat.config'));
create policy banned_words_update on public.banned_words for update to authenticated
  using (public.has_permission('chat.config')) with check (public.has_permission('chat.config'));
create policy banned_words_delete on public.banned_words for delete to authenticated
  using (public.has_permission('chat.config'));

create policy chat_reports_select on public.chat_reports for select to authenticated
  using (public.has_permission('chat.moderate'));

create policy user_mutes_select on public.user_mutes for select to authenticated
  using (user_id = (select auth.uid()));
create policy user_mutes_insert on public.user_mutes for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy user_mutes_delete on public.user_mutes for delete to authenticated
  using (user_id = (select auth.uid()));

create policy chat_bans_select on public.chat_bans for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('chat.moderate'));

-- Public chat channel: any signed-in player not banned from chat.
create policy public_chat_read on realtime.messages for select to authenticated
  using ((select realtime.topic()) = 'public-chat'
         and public.chat_restriction((select auth.uid())) is distinct from 'ban');

grant execute on function public.chat_restriction(uuid) to authenticated;

-- Moderator actions are logged.
create trigger audit after insert or update or delete on public.chat_presets
  for each row execute function public.audit_row();
create trigger audit after insert or update or delete on public.banned_words
  for each row execute function public.audit_row();
create trigger audit after update on public.chat_reports
  for each row execute function public.audit_row();
create trigger audit after insert or update on public.chat_bans
  for each row execute function public.audit_row();
create trigger audit after update on public.public_messages
  for each row execute function public.audit_row();

-- ---------------------------------------------------------------------------
-- Retention: old public messages go (reported ones wait for a decision).
-- ---------------------------------------------------------------------------
create or replace function public.chat_cleanup()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.public_messages m
   where m.created_at < now() - make_interval(days => public.setting_int('retention.public_chat_days'))
     and not exists (select 1 from public.chat_reports r where r.message_id = m.id and r.status = 'open')
$$;
revoke execute on function public.chat_cleanup() from public, anon, authenticated;
select cron.schedule('chat-cleanup', '17 3 * * *', 'select public.chat_cleanup()');

-- Starting preset texts (the owner edits them in the dashboard).
insert into public.chat_presets (text, exclusive, sort) values
  ('{"ar": "السلام عليكم"}', false, 10),
  ('{"ar": "هلا والله"}', false, 20),
  ('{"ar": "جاهزين؟"}', false, 30),
  ('{"ar": "يلا بسرعة"}', false, 40),
  ('{"ar": "أحسنت!"}', false, 50),
  ('{"ar": "ما شاء الله عليك"}', false, 60),
  ('{"ar": "صعبة!"}', false, 70),
  ('{"ar": "حظ أوفر"}', false, 80),
  ('{"ar": "مرة ثانية!"}', false, 90),
  ('{"ar": "مع السلامة"}', false, 100),
  ('{"ar": "الذهبي وصل"}', true, 200),
  ('{"ar": "لا أحد يلحقني"}', true, 210),
  ('{"ar": "تحدّي!"}', true, 220);
