-- Step 23, A6: play again when someone leaves, the vibration switch, the
-- chat's bots and presence.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(19);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000a601', 'authenticated', 'authenticated', 'a6a@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000a602', 'authenticated', 'authenticated', 'a6b@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000a603', 'authenticated', 'authenticated', 'a6c@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

create or replace function pg_temp.uid(n int) returns uuid language sql as $$
  select ('00000000-0000-0000-0000-00000000a60' || n)::uuid $$;
create or replace function pg_temp.as_(n int) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-0000-0000-00000000a60' || n, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;

with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة أ٦"}', 992) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فئة أ٦"}', 10 from t where k = 'group' returning id)
insert into t select 'cat', id from x;
insert into questions (category_id, format_key, level, prompt, status)
select v::uuid, 'typed', 1, 'سؤال أ٦', 'approved' from t where k = 'cat';

-- --- Play again -----------------------------------------------------------------
select pg_temp.as_(1);
insert into t values ('code', create_room('quick',
  jsonb_build_object('group_ids', jsonb_build_array((select v from t where k = 'group')))));
select join_room((select v from t where k = 'code'), 'أ');
select pg_temp.as_(2); select join_room((select v from t where k = 'code'), 'ب');
select pg_temp.as_(3); select join_room((select v from t where k = 'code'), 'ج');
select pg_temp.root();
insert into t select 'room', id from rooms where code = (select v from t where k = 'code');
update rooms set status = 'finished', finished_at = now(), round = 2 where id = pg_temp.room();

select pg_temp.as_(1);
select is(play_again(pg_temp.room()), false, 'one of three agreed');
select pg_temp.as_(3);
select leave_room(pg_temp.room());
select pg_temp.root();
select is((select status from rooms where id = pg_temp.room()), 'finished',
          'someone left, but another has not agreed yet');
select pg_temp.as_(2);
select is(play_again(pg_temp.room()), true, 'everyone still here agreed: it starts over');
select pg_temp.root();
select is((select status from rooms where id = pg_temp.room()), 'waiting', 'back to waiting');

update rooms set status = 'finished', finished_at = now(), round = 2 where id = pg_temp.room();
select pg_temp.as_(1);
select is(play_again(pg_temp.room()), false, 'the host agreed, the other has not');
select pg_temp.as_(2);
select leave_room(pg_temp.room());
select pg_temp.root();
select is((select array[status, round::text] from rooms where id = pg_temp.room()), array['waiting', '0'],
          'the one who had not agreed left: it starts over');
select is((select wants_again from room_players where room_id = pg_temp.room() and user_id = pg_temp.uid(1)), false,
          'the agreements are cleared');

update rooms set status = 'finished', finished_at = now() where id = pg_temp.room();
select pg_temp.as_(1);
select leave_room(pg_temp.room());
select pg_temp.root();
select is((select status from rooms where id = pg_temp.room()), 'closed', 'an emptied finished room closes');
select ok(not has_function_privilege('authenticated', 'public.room_restart(uuid)', 'execute'),
          'players cannot restart a room by themselves');

-- --- Account --------------------------------------------------------------------
select pg_temp.as_(1);
select is((my_account() -> 'settings' ->> 'vibration_on')::boolean, true, 'vibration starts on');
update profile_settings set vibration_on = false where user_id = pg_temp.uid(1);
select is((my_account() -> 'settings' ->> 'vibration_on')::boolean, false, 'the player switches it off');
update profile_settings set vibration_on = false where user_id = pg_temp.uid(2);
select pg_temp.root();
select is((select vibration_on from profile_settings where user_id = pg_temp.uid(2)), true,
          'nobody switches it for another player');

-- --- Chat -----------------------------------------------------------------------
update profiles set bot = '{"color": "pink", "face": "wink", "extra": "none"}' where id = pg_temp.uid(1);
with x as (insert into public_messages (user_id, body) values (pg_temp.uid(1), 'رسالة أ٦') returning id)
insert into t select 'msg', id from x;
select is((select public_message_json(m) -> 'bot' ->> 'face' from public_messages m
            where id = (select v::bigint from t where k = 'msg')), 'wink', 'a message carries the writer''s bot');
select is((select (public_message_json(m) ->> 'gold')::boolean from public_messages m
            where id = (select v::bigint from t where k = 'msg')), false, 'and whether the writer is gold');

-- Realtime keeps one partition per day and makes them only while clients
-- connect: write into the newest day that exists, so the test does not
-- depend on the date (only the access rules are being checked).
insert into t select 'rt_day', (max(to_date(right(c.relname, 10), 'YYYY_MM_DD')) + interval '12 hours')::text
  from pg_inherits i join pg_class c on c.oid = i.inhrelid join pg_class p on p.oid = i.inhparent
  join pg_namespace n on n.oid = p.relnamespace
 where n.nspname = 'realtime' and p.relname = 'messages';
create or replace function pg_temp.rt(topic text, ext text) returns text language sql as $$
  select format('insert into realtime.messages (topic, extension, inserted_at) values (%L, %L, %L)',
                topic, ext, (select v from t where k = 'rt_day'))
$$;
select pg_temp.as_(1);
select set_config('realtime.topic', 'public-chat', true);
select lives_ok(pg_temp.rt('public-chat', 'presence'), 'a player announces presence on the chat page');
select throws_ok(pg_temp.rt('public-chat', 'broadcast'), '42501', null, 'a player cannot broadcast a forged message');
select set_config('realtime.topic', 'room:00000000-0000-0000-0000-000000000000', true);
select throws_ok(pg_temp.rt('room:00000000-0000-0000-0000-000000000000', 'presence'),
                 '42501', null, 'the chat policy opens no other channel');
select pg_temp.root();
insert into chat_bans (user_id, kind) values (pg_temp.uid(2), 'ban');
select pg_temp.as_(2);
select set_config('realtime.topic', 'public-chat', true);
select throws_ok(pg_temp.rt('public-chat', 'presence'), '42501', null, 'a banned player announces nothing');

select pg_temp.root();
select is((select count(*)::int from app_settings
            where is_public and key in ('account.guest_sections', 'account.privacy_url', 'account.contact_url',
              'chat.show_online', 'chat.show_typing', 'chat.public_presets', 'news.new_days', 'share.result_link')),
          8, 'the new settings reach the app');

select * from finish();
rollback;
