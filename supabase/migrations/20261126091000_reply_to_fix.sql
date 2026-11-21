-- Step 23, batch B4 (fix): reply_to is both a parameter and a column; qualify it.
create or replace function public.send_public_message(body text, reply_to bigint default null)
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
  if send_public_message.reply_to is not null
     and not exists (select 1 from public.public_messages o
                      where o.id = send_public_message.reply_to and o.deleted_at is null) then
    perform public.room_error('bad_reply');
  end if;

  insert into public.public_messages (user_id, body, reply_to)
  values (uid, text_in, send_public_message.reply_to) returning * into msg;
  perform realtime.send(public.public_message_json(msg), 'message', 'public-chat', true);
  return msg.id;
end;
$$;
revoke execute on function public.send_public_message(text, bigint) from public, anon;
