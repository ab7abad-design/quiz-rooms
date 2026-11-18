-- room_signal: read the row as JSON. A CASE over NEW.<field> fails on tables
-- that lack that field (PL/pgSQL resolves every branch), which broke every
-- insert into rooms.
create or replace function public.room_signal()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  r jsonb := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  rid uuid;
begin
  if tg_table_name = 'rooms' then
    rid := (r ->> 'id')::uuid;
  elsif tg_table_name = 'kick_ballots' then
    select room_id into rid from public.kick_votes where id = (r ->> 'vote_id')::uuid;
  else
    rid := (r ->> 'room_id')::uuid;
  end if;
  if rid is not null then
    perform realtime.send(jsonb_build_object('table', tg_table_name), 'changed', 'room:' || rid, true);
  end if;
  return null;
end;
$$;
revoke execute on function public.room_signal() from public, anon, authenticated;
