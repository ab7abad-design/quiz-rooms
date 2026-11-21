-- Step 23, batch B4: typed room chat (per mode), invite cards and replies in
-- the public chat, and news.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(20);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000f101', 'authenticated', 'authenticated', 'na@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000f102', 'authenticated', 'authenticated', 'nb@test.local', false, '00000000-0000-0000-0000-000000000000');
update profiles set display_name = case id when '00000000-0000-0000-0000-00000000f101' then 'سعد' else 'منى' end
 where id in ('00000000-0000-0000-0000-00000000f101', '00000000-0000-0000-0000-00000000f102');
-- Both are signed-in players who may write in the public chat.
update app_settings set value = '0' where key in ('chat.min_interval_ms', 'chat.room_min_interval_ms');

create temp table t (k text primary key, v text);
grant all on t to public;
with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة دردشة"}', 993) returning id)
insert into t select 'group', id from x;
insert into banned_words (word, action) values ('كلمةممنوعة', 'reject');

create or replace function pg_temp.as_(n int) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-0000-0000-00000000f10' || n, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;

-- --- Room: typed messages -----------------------------------------------------------------
select pg_temp.as_(1);
insert into t values ('code', create_room('quick', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')))));
select pg_temp.root();
insert into t select 'room', id from rooms where code = (select v from t where k = 'code');
select pg_temp.as_(1); select join_room((select v from t where k = 'code'), 'سعد');
select pg_temp.as_(2); select join_room((select v from t where k = 'code'), 'منى');

select pg_temp.as_(1);
select ok(room_chat_typed(pg_temp.room()), 'typing is on by default');
select lives_ok($q$select send_room_text(pg_temp.room(), '  يلا   نبدأ  ')$q$, 'a player types in the room');
select is((select body from room_chat_history(pg_temp.room()) order by id desc limit 1), 'يلا نبدأ',
          'the text is tidied and kept');
select throws_ok($q$select send_room_text(pg_temp.room(), 'هذه كلمةممنوعة هنا')$q$, '22023', 'blocked_word',
                 'banned words are refused in the room too');
select throws_ok($q$select send_room_text(pg_temp.room(), repeat('ا', 500))$q$, '22023', 'bad_length',
                 'too long is refused');
select pg_temp.root();
update game_modes set params = params || '{"chat_typed": false}'::jsonb where key = 'quick';
select pg_temp.as_(2);
select ok(not room_chat_typed(pg_temp.room()), 'the dashboard can turn typing off');
select throws_ok($q$select send_room_text(pg_temp.room(), 'مرحبا')$q$, '22023', 'typed_chat_off',
                 'with typing off, typed text is refused');
select pg_temp.root();
insert into t select 'preset', id from chat_presets where enabled and not exclusive order by sort limit 1;
select pg_temp.as_(2);
select lives_ok($q$select send_room_message(pg_temp.room(), (select v::uuid from t where k = 'preset'))$q$,
                'quick messages still work');

-- --- Public chat: replies -------------------------------------------------------------------
select pg_temp.as_(1);
insert into t values ('m1', send_public_message('السلام عليكم')::text);
select pg_temp.as_(2);
insert into t values ('m2', send_public_message('وعليكم السلام', (select v::bigint from t where k = 'm1'))::text);
select pg_temp.root();
select is((select public_message_json(m) -> 'reply' ->> 'name' from public_messages m where id = (select v::bigint from t where k = 'm2')),
          'سعد', 'a reply shows who it answers');
select pg_temp.as_(2);
select throws_ok($q$select send_public_message('رد', 999999999)$q$, '22023', 'bad_reply', 'replying to nothing is refused');

-- --- Public chat: invite cards ------------------------------------------------------------
select pg_temp.as_(1);
insert into t values ('inv', share_room_to_chat(pg_temp.room())::text);
select pg_temp.root();
select is((select public_message_json(m) -> 'room' ->> 'code' from public_messages m where id = (select v::bigint from t where k = 'inv')),
          (select v from t where k = 'code'), 'the invite card carries the room code');
select is((select (public_message_json(m) -> 'room' ->> 'players')::int from public_messages m where id = (select v::bigint from t where k = 'inv')),
          2, 'and how many are in it');
select pg_temp.as_(1);
select throws_ok($q$select share_room_to_chat(pg_temp.room())$q$, '22023', 'too_fast', 'one invite a minute');
select pg_temp.root();
update rooms set is_private = true where id = pg_temp.room();
update app_settings set value = '0' where key = 'chat.invite_interval_ms';
select pg_temp.as_(2);
select throws_ok($q$select share_room_to_chat(pg_temp.room())$q$, '22023', 'private_room', 'private rooms are not shared');

-- --- News -------------------------------------------------------------------------------------
select pg_temp.as_(1);
select throws_ok($q$insert into news (title) values ('{"ar": "خبر"}')$q$, '42501', null, 'players cannot write news');
select pg_temp.root();
insert into news (id, kind, title, body, published, featured, event_at) values
  ('00000000-0000-0000-0000-0000000aa001', 'contest', '{"ar": "تحدي الجمعة"}', '{"ar": "الساعة 9"}', true, true, now() + interval '2 days'),
  ('00000000-0000-0000-0000-0000000aa002', 'update', '{"ar": "مسودة"}', '{"ar": ""}', false, false, null),
  ('00000000-0000-0000-0000-0000000aa003', 'category', '{"ar": "قريباً"}', '{"ar": ""}', true, false, null);
update news set publish_at = now() + interval '1 day' where id = '00000000-0000-0000-0000-0000000aa003';
select pg_temp.as_(2);
select is((select count(*)::int from news_feed()), 1, 'players see only published news that is due');
select is((select count(*)::int from news), 1, 'and cannot read drafts directly');
select lives_ok($q$select remind_news('00000000-0000-0000-0000-0000000aa001')$q$, 'a player asks for a reminder');
select is((select (f ->> 'reminded')::boolean from news_feed() f), true, 'the feed shows it');
select throws_ok($q$select remind_news('00000000-0000-0000-0000-0000000aa002')$q$, '22023', 'news_not_found',
                 'no reminder on a draft');

select * from finish();
rollback;
