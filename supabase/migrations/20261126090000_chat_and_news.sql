-- Step 23, batch B4: chat and news.
--
-- Room chat: players can now type, where the mode allows it (mode param
-- chat_typed, edited in the dashboard); quick messages always work. Typed
-- text goes through the same banned-word filter as the public chat.
-- Public chat: a pinned announcement (settings chat.pinned_title /
-- chat.pinned_text, empty = hidden), room invite cards («join»), and replies.
-- News: written in the dashboard (permission news.manage), read by everyone;
-- a player can ask to be reminded of a dated item.

update public.game_modes set params = params || '{"chat_typed": true}'::jsonb
 where key in ('quick', 'top_ten', 'board');

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('chat.pinned_title', '""', 'text', 'chat', '{"ar": "عنوان الإعلان المثبّت في الدردشة العامة (فارغ = لا إعلان)"}', true),
  ('chat.pinned_text', '""', 'text', 'chat', '{"ar": "نص الإعلان المثبّت في الدردشة العامة"}', true),
  ('chat.invite_interval_ms', '60000', 'int', 'chat', '{"ar": "أقل فاصل بين دعوتين للغرف في الدردشة العامة"}', false)
on conflict (key) do nothing;

insert into public.permissions (key, description, owner_default, sort) values
  ('news.manage', '{"ar": "كتابة الأخبار ونشرها"}', true, 75)
on conflict (key) do nothing;

insert into public.ui_texts (key, locale, value) values
  ('room.error.typed_chat_off', 'ar', 'الكتابة مقفلة في هذا النمط، استخدم الرسائل السريعة'),
  ('room.error.private_room', 'ar', 'لا تُشارك الغرف الخاصة في الدردشة العامة'),
  ('room.error.bad_reply', 'ar', 'الرسالة التي ترد عليها غير موجودة'),
  ('room.error.news_not_found', 'ar', 'الخبر غير موجود')
on conflict (key, locale) do nothing;

-- ---------------------------------------------------------------------------
-- Shared text checks: length and banned words (reject or mask)
-- ---------------------------------------------------------------------------
create or replace function public.chat_clean_text(body text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  text_in text := btrim(regexp_replace(coalesce(body, ''), '\s+', ' ', 'g'));
  normalized text;
  w record;
begin
  if text_in = '' or char_length(text_in) > public.setting_int('chat.max_length') then
    perform public.room_error('bad_length');
  end if;
  normalized := ' ' || public.normalize_ar(text_in) || ' ';
  for w in select word, public.banned_words.normalized as n, action from public.banned_words loop
    if normalized like '% ' || w.n || ' %' then
      if w.action = 'reject' then perform public.room_error('blocked_word'); end if;
      text_in := regexp_replace(text_in,
        regexp_replace(w.word, '([.^$*+?()\[\]{}|\\])', '\\\1', 'g'),
        repeat('*', char_length(w.word)), 'gi');
    end if;
  end loop;
  return text_in;
end;
$$;
revoke execute on function public.chat_clean_text(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Room chat: typed messages beside the quick ones
-- ---------------------------------------------------------------------------
alter table public.room_messages alter column preset_id drop not null;
alter table public.room_messages add column body text;
alter table public.room_messages add constraint room_messages_preset_or_body
  check (preset_id is not null or (body is not null and length(btrim(body)) > 0));

create or replace function public.send_room_text(room uuid, body text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  clean text;
  msg public.room_messages;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  if not coalesce((select (m.params ->> 'chat_typed')::boolean from public.game_modes m where m.id = r.mode_id), true) then
    perform public.room_error('typed_chat_off');
  end if;
  if public.chat_restriction(uid) is not null then perform public.room_error('chat_muted'); end if;
  if exists (select 1 from public.room_messages
              where room_id = room and user_id = uid
                and created_at > now() - make_interval(secs => public.setting_int('chat.room_min_interval_ms') / 1000.0)) then
    perform public.room_error('too_fast');
  end if;
  clean := public.chat_clean_text(body);
  insert into public.room_messages (room_id, user_id, body) values (room, uid, clean) returning * into msg;
  perform realtime.send(
    jsonb_build_object('id', msg.id, 'user_id', uid, 'body', clean, 'created_at', msg.created_at),
    'chat', 'room:' || room, true);
end;
$$;
revoke execute on function public.send_room_text(uuid, text) from public, anon;

drop function public.room_chat_history(uuid);
create function public.room_chat_history(room uuid)
returns table (id bigint, user_id uuid, preset_id uuid, body text, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  return query
    select * from (select m.id, m.user_id, m.preset_id, m.body, m.created_at from public.room_messages m
                    where m.room_id = room order by m.id desc
                    limit public.setting_int('chat.room_history_limit')) recent
    order by 1;
end;
$$;
revoke execute on function public.room_chat_history(uuid) from public, anon;

-- Whether this room's mode allows typing (the app hides the field when not).
create or replace function public.room_chat_typed(room uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((m.params ->> 'chat_typed')::boolean, true)
    from public.rooms r join public.game_modes m on m.id = r.mode_id where r.id = room
$$;
revoke execute on function public.room_chat_typed(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- Public chat: invite cards and replies
-- ---------------------------------------------------------------------------
alter table public.public_messages
  add column kind text not null default 'text' check (kind in ('text', 'invite')),
  add column room_id uuid references public.rooms (id) on delete set null,
  add column reply_to bigint references public.public_messages (id) on delete set null;

create or replace function public.public_message_json(m public.public_messages)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', m.id, 'user_id', m.user_id, 'body', m.body, 'created_at', m.created_at, 'kind', m.kind,
    'name', (select display_name from public.profiles where id = m.user_id),
    'avatar_id', (select avatar_id from public.profiles where id = m.user_id),
    'photo', (select custom_avatar_path from public.profiles where id = m.user_id),
    'badge', public.staff_badge(m.user_id),
    'reply', (select jsonb_build_object('id', o.id, 'user_id', o.user_id,
                                        'name', (select display_name from public.profiles where id = o.user_id),
                                        'body', case when o.deleted_at is null then left(o.body, 80) end)
                from public.public_messages o where o.id = m.reply_to),
    'room', (select jsonb_build_object('code', r.code, 'status', r.status, 'mode_key', gm.key, 'mode_name', gm.name,
                                       'players', (select count(*) from public.room_players p
                                                    where p.room_id = r.id and p.status = 'active'),
                                       'max_players', r.max_players)
               from public.rooms r join public.game_modes gm on gm.id = r.mode_id
              where r.id = m.room_id and m.kind = 'invite'))
$$;
revoke execute on function public.public_message_json(public.public_messages) from public, anon, authenticated;

-- Who may write in the public chat (shared by text and invites).
create or replace function public.public_chat_writer(uid uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.user_flag(uid, 'public_chat_write') then perform public.room_error('guests_read_only'); end if;
  if public.chat_restriction(uid) is not null then perform public.room_error('chat_muted'); end if;
  if (select display_name from public.profiles where id = uid) is null then
    perform public.room_error('name_required');
  end if;
end;
$$;
revoke execute on function public.public_chat_writer(uuid) from public, anon, authenticated;

drop function public.send_public_message(text);
create function public.send_public_message(body text, reply_to bigint default null)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  text_in text;
  msg public.public_messages;
begin
  perform public.public_chat_writer(uid);
  text_in := public.chat_clean_text(body);
  if exists (select 1 from public.public_messages
              where user_id = uid
                and created_at > now() - make_interval(secs => public.setting_int('chat.min_interval_ms') / 1000.0)) then
    perform public.room_error('too_fast');
  end if;
  if exists (select 1 from public.public_messages
              where user_id = uid and kind = 'text' and public.normalize_ar(public_messages.body) = public.normalize_ar(text_in)
                and created_at > now() - make_interval(secs => public.setting_int('chat.duplicate_window_ms') / 1000.0)) then
    perform public.room_error('duplicate');
  end if;
  if reply_to is not null and not exists (select 1 from public.public_messages o
                                           where o.id = reply_to and o.deleted_at is null) then
    perform public.room_error('bad_reply');
  end if;

  insert into public.public_messages (user_id, body, reply_to)
  values (uid, text_in, send_public_message.reply_to) returning * into msg;
  perform realtime.send(public.public_message_json(msg), 'message', 'public-chat', true);
  return msg.id;
end;
$$;
revoke execute on function public.send_public_message(text, bigint) from public, anon;

-- A member shares a public, waiting room in the public chat as an invite card.
create or replace function public.share_room_to_chat(room uuid)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  msg public.public_messages;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  if r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  if r.is_private then perform public.room_error('private_room'); end if;
  perform public.public_chat_writer(uid);
  if exists (select 1 from public.public_messages
              where user_id = uid and kind = 'invite'
                and created_at > now() - make_interval(secs => public.setting_int('chat.invite_interval_ms') / 1000.0)) then
    perform public.room_error('too_fast');
  end if;
  insert into public.public_messages (user_id, body, kind, room_id)
  values (uid, r.code, 'invite', room) returning * into msg;
  perform realtime.send(public.public_message_json(msg), 'message', 'public-chat', true);
  return msg.id;
end;
$$;
revoke execute on function public.share_room_to_chat(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- News
-- ---------------------------------------------------------------------------
create table public.news (
  id          uuid primary key default gen_random_uuid(),
  kind        text not null default 'update' check (kind in ('update', 'contest', 'category', 'gold')),
  title       jsonb not null check (title ? 'ar'),
  body        jsonb not null default '{"ar": ""}'::jsonb,
  cta_label   jsonb,
  -- Where the button goes: an app place (rooms, modes, profile, account,
  -- chat, store) or a web address (https://...).
  cta_target  text check (cta_target is null or cta_target ~ '^(rooms|modes|profile|account|chat|store|https://.+)$'),
  featured    boolean not null default false,
  published   boolean not null default false,
  publish_at  timestamptz not null default now(),
  event_at    timestamptz,
  sort        int not null default 0,
  created_by  uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index news_live_idx on public.news (publish_at desc) where published;
create trigger news_updated_at before update on public.news
  for each row execute function public.set_updated_at();
create trigger audit after insert or update or delete on public.news
  for each row execute function public.audit_row();

create table public.news_reminders (
  news_id    uuid not null references public.news (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (news_id, user_id)
);

alter table public.news enable row level security;
alter table public.news_reminders enable row level security;
create policy news_select on public.news for select to authenticated
  using ((published and publish_at <= now()) or public.has_permission('news.manage'));
create policy news_insert on public.news for insert to authenticated
  with check (public.has_permission('news.manage'));
create policy news_update on public.news for update to authenticated
  using (public.has_permission('news.manage')) with check (public.has_permission('news.manage'));
create policy news_delete on public.news for delete to authenticated
  using (public.has_permission('news.manage'));
create policy news_reminders_select on public.news_reminders for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('news.manage'));

-- Published news for the app, newest first, with my reminder flag.
create or replace function public.news_feed()
returns setof jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', n.id, 'kind', n.kind, 'title', n.title, 'body', n.body, 'cta_label', n.cta_label,
    'cta_target', n.cta_target, 'featured', n.featured, 'publish_at', n.publish_at, 'event_at', n.event_at,
    'reminded', exists (select 1 from public.news_reminders x where x.news_id = n.id and x.user_id = (select auth.uid())))
  from public.news n
  where n.published and n.publish_at <= now()
  order by n.featured desc, n.sort, n.publish_at desc
$$;
revoke execute on function public.news_feed() from public, anon;

-- «ذكّرني»: the reminder itself is sent by notifications later (step 24+);
-- for now the wish is kept.
create or replace function public.remind_news(news uuid, wants boolean default true)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
begin
  if not exists (select 1 from public.news n where n.id = news and n.published and n.publish_at <= now()) then
    perform public.room_error('news_not_found');
  end if;
  if wants then
    insert into public.news_reminders (news_id, user_id) values (news, uid) on conflict do nothing;
  else
    delete from public.news_reminders where news_id = news and user_id = uid;
  end if;
end;
$$;
revoke execute on function public.remind_news(uuid, boolean) from public, anon;
