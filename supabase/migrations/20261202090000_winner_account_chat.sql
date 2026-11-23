-- Step 23, A6: winner, account, public chat and news in the new design.
-- * «العب مرة أخرى» no longer hangs when a player who did not agree leaves
--   (or is removed): the agreement is counted again. An emptied finished
--   room closes.
-- * The vibration switch.
-- * Public chat: each message carries the writer's bot and gold flag; who is
--   on the page and who is typing travel as presence. Presence only: players
--   still cannot broadcast, so they cannot forge a message.
-- * Settings for these pages.

alter table public.profile_settings add column vibration_on boolean not null default true;

-- --- Play again -----------------------------------------------------------------

-- Everyone still here agreed: same room, same players, back to waiting.
create or replace function public.room_restart(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.room_answers where room_id = room;
  delete from public.room_rounds where room_id = room;
  delete from public.room_board where room_id = room;
  delete from public.room_category_picks where room_id = room;
  delete from public.kick_votes where room_id = room;
  update public.rooms
     set status = 'waiting', started_at = null, finished_at = null,
         phase = null, phase_started_at = null, phase_deadline = null,
         round = 0, total_rounds = null, leader_ids = '{}', board_order = '{}', board_turn = 0,
         ready_deadline = null, countdown_resets = 0
   where id = room;
  update public.room_players set is_ready = false, phase_ready = null, wants_again = false
   where room_id = room;
end;
$$;
revoke execute on function public.room_restart(uuid) from public, anon, authenticated;

create or replace function public.play_again(room uuid, wants boolean default true)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'finished' then perform public.room_error('not_finished'); end if;
  update public.room_players set wants_again = wants
   where room_id = room and user_id = uid and status = 'active';
  if not found then raise exception 'not a member' using errcode = '42501'; end if;
  if exists (select 1 from public.room_players
              where room_id = room and status = 'active' and not wants_again) then
    return false;
  end if;
  perform public.room_restart(room);
  return true;
end;
$$;
revoke execute on function public.play_again(uuid, boolean) from public, anon;
grant execute on function public.play_again(uuid, boolean) to authenticated;

create or replace function public.room_after_leave(room uuid, leaver uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  next_host uuid;
  r public.rooms;
begin
  select * into r from public.rooms where id = room for update;
  update public.kick_votes set result = 'cancelled', resolved_at = now()
   where room_id = room and target_id = leaver and result is null;
  delete from public.room_category_picks where room_id = room and user_id = leaver;

  if not exists (select 1 from public.room_players where room_id = room and status = 'active') then
    update public.rooms set status = 'closed', finished_at = coalesce(finished_at, now())
     where id = room and status in ('waiting', 'playing', 'finished');
    return;
  end if;
  if r.host_id = leaver then
    select user_id into next_host from public.room_players
     where room_id = room and status = 'active' order by joined_at limit 1;
    update public.rooms set host_id = next_host where id = room;
  end if;
  -- The one who left was the last not to agree to play again.
  if r.status = 'finished'
     and not exists (select 1 from public.room_players
                      where room_id = room and status = 'active' and not wants_again) then
    perform public.room_restart(room);
  end if;
end;
$$;
revoke execute on function public.room_after_leave(uuid, uuid) from public, anon, authenticated;

-- The room is locked before the player, in play_again's order, so leaving
-- and agreeing at the same moment cannot deadlock.
create or replace function public.leave_room(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare uid uuid := public.require_uid();
begin
  perform 1 from public.rooms where id = room for update;
  update public.room_players set status = 'left', left_at = now(), is_ready = false, team_leader = false
   where room_id = room and user_id = uid and status = 'active';
  if found then perform public.room_after_leave(room, uid); end if;
end;
$$;
revoke execute on function public.leave_room(uuid) from public, anon;
grant execute on function public.leave_room(uuid) to authenticated;

-- --- Public chat ----------------------------------------------------------------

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
    'bot', (select bot from public.profiles where id = m.user_id),
    'gold', public.user_is_top_tier(m.user_id),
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

-- Who is on the page and who is typing: presence, never broadcast.
create policy public_chat_presence on realtime.messages for insert to authenticated
  with check (realtime.messages.extension = 'presence'
              and (select realtime.topic()) = 'public-chat'
              and public.chat_restriction((select auth.uid())) is distinct from 'ban');

-- --- Settings -------------------------------------------------------------------

insert into public.app_settings (key, value, value_type, section, description, is_public, input, choices) values
  ('account.guest_sections', '[]', 'json', 'accounts',
   '{"ar": "ما يراه الزائر في «حسابي» غير الدخول والإعدادات"}', true, 'multi',
   '[{"value": "profile", "label": {"ar": "الاسم والشخصية"}},
     {"value": "stats", "label": {"ar": "الإحصائيات"}},
     {"value": "gold", "label": {"ar": "بطاقة الذهبي"}}]'),
  ('account.privacy_url', '""', 'text', 'accounts',
   '{"ar": "رابط الخصوصية والشروط يبدأ بـ https (فارغ = يختفي السطر)"}', true, null, null),
  ('account.contact_url', '""', 'text', 'accounts',
   '{"ar": "رابط تواصل معنا: https أو mailto (فارغ = يختفي السطر)"}', true, null, null),
  ('chat.show_online', 'true', 'bool', 'chat',
   '{"ar": "عرض عدد الموجودين في المحادثة العامة الآن"}', true, null, null),
  ('chat.show_typing', 'true', 'bool', 'chat',
   '{"ar": "عرض «يكتب الآن» في المحادثة العامة (يزيد رسائل الاتصال المباشر)"}', true, null, null),
  ('chat.public_presets', 'true', 'bool', 'chat',
   '{"ar": "إظهار الرسائل الجاهزة في المحادثة العامة"}', true, null, null),
  ('news.new_days', '7', 'int', 'chat',
   '{"ar": "الخبر يُعد جديداً لهذا العدد من الأيام ما لم يفتحه اللاعب"}', true, null, null),
  ('share.result_link', '""', 'text', 'brand',
   '{"ar": "رابط يُرفق مع مشاركة نتيجة المباراة (فارغ = بلا رابط)"}', true, null, null)
on conflict (key) do nothing;
