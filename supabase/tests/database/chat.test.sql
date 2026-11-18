-- Chat: room presets (exclusive for gold), public chat rules, reports,
-- personal mutes, moderator restrictions.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(22);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000c001', 'authenticated', 'authenticated', 'a@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000c002', 'authenticated', 'authenticated', null, true, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000c003', 'authenticated', 'authenticated', 'mod@test.local', false, '00000000-0000-0000-0000-000000000000');
update profiles set display_name = 'سعد' where id = '00000000-0000-0000-0000-00000000c001';
update profiles set display_name = 'زائر' where id = '00000000-0000-0000-0000-00000000c002';
insert into staff_roles (id, name, show_badge, badge) values
  ('00000000-0000-0000-0000-00000000c0f1', '{"ar": "مشرف دردشة"}', true, '{"ar": "مشرف"}');
insert into role_permissions values ('00000000-0000-0000-0000-00000000c0f1', 'chat.moderate');
insert into staff_members (user_id, role_id) values ('00000000-0000-0000-0000-00000000c003', '00000000-0000-0000-0000-00000000c0f1');
insert into banned_words (word, action) values ('كلمةسيئة', 'reject'), ('مزعج', 'mask');
-- Rate limits off for the test; restored by rollback.
update app_settings set value = '0' where key in ('chat.min_interval_ms', 'chat.room_min_interval_ms');

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create temp table t (k text primary key, v text);
grant all on t to public;
create or replace function pg_temp.preset(exclusive boolean) returns uuid language sql as $$
  select id from public.chat_presets where chat_presets.exclusive = preset.exclusive and enabled order by sort limit 1
$$;

-- --- Room chat -------------------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000c002');
insert into t values ('room', join_room(create_room('quick', jsonb_build_object('group_ids',
  jsonb_build_array((select id from question_groups where name ->> 'ar' = 'جغرافيا')))), 'زائر'));
select lives_ok($$select send_room_message((select v::uuid from t where k = 'room'), pg_temp.preset(false))$$,
                'a guest uses room presets');
select throws_ok($$select send_room_message((select v::uuid from t where k = 'room'), pg_temp.preset(true))$$,
                 '22023', 'exclusive_preset', 'exclusive presets are for gold');
select is((select count(*)::int from room_chat_history((select v::uuid from t where k = 'room'))), 1,
          'room history has the message');
select pg_temp.as_('00000000-0000-0000-0000-00000000c001');
select throws_ok($$select send_room_message((select v::uuid from t where k = 'room'), pg_temp.preset(false))$$,
                 '42501', null, 'outsiders cannot write in a room');
select pg_temp.root();
insert into tier_grants (user_id, tier_id, source) values
  ('00000000-0000-0000-0000-00000000c002', (select id from tiers where key = 'gold'), 'admin');
select pg_temp.as_('00000000-0000-0000-0000-00000000c002');
select lives_ok($$select send_room_message((select v::uuid from t where k = 'room'), pg_temp.preset(true))$$,
                'gold may use exclusive presets');
select pg_temp.root();
delete from tier_grants where user_id = '00000000-0000-0000-0000-00000000c002';

-- --- Public chat -------------------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000c002');
select throws_ok($$select send_public_message('مرحبا')$$, '22023', 'guests_read_only', 'guests only read');
select ok((select count(*) from public_chat_history()) >= 0, 'guests can read the history');

select pg_temp.as_('00000000-0000-0000-0000-00000000c001');
insert into t values ('m1', send_public_message('  السلام   عليكم  '));
select pg_temp.root();
select is((select body from public_messages where id = (select v::bigint from t where k = 'm1')),
          'السلام عليكم', 'spaces are tidied');
select pg_temp.as_('00000000-0000-0000-0000-00000000c001');
select throws_ok($$select send_public_message('السلام عليكم')$$, '22023', 'duplicate', 'the same message twice is blocked');
select throws_ok($$select send_public_message('هذه كلمةسيئة')$$, '22023', 'blocked_word', 'a rejected word blocks the message');
insert into t values ('m2', send_public_message('صوت مزعج جداً'));
select pg_temp.root();
select is((select body from public_messages where id = (select v::bigint from t where k = 'm2')),
          'صوت **** جداً', 'a masked word is starred');
select pg_temp.as_('00000000-0000-0000-0000-00000000c001');
select throws_ok($$select send_public_message(repeat('ا', 500))$$, '22023', 'bad_length', 'too long a message');
select is((select count(*)::int from public_messages), 0, 'players cannot read the table directly');

-- Report and personal mute
select pg_temp.as_('00000000-0000-0000-0000-00000000c002');
select lives_ok($$select report_message((select v::bigint from t where k = 'm2'), 'إزعاج')$$, 'a guest can report');
select lives_ok($$insert into user_mutes (user_id, muted_id) values ('00000000-0000-0000-0000-00000000c002', '00000000-0000-0000-0000-00000000c001')$$,
                'a player mutes someone');
select is((select count(*)::int from user_mutes), 1, 'a player sees their own mute list');

-- --- Moderation ------------------------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000c001');
select throws_ok($$select mod_delete_message((select v::bigint from t where k = 'm1'))$$, '42501', null,
                 'players cannot delete messages');
select pg_temp.as_('00000000-0000-0000-0000-00000000c003');
select is((select count(*)::int from chat_reports where status = 'open'), 1, 'moderator sees the report');
select lives_ok($$select mod_delete_message((select v::bigint from t where k = 'm2'))$$, 'moderator deletes');
select is((select status from chat_reports limit 1), 'actioned', 'deleting closes the report');
insert into t values ('ban', mod_restrict_user('00000000-0000-0000-0000-00000000c001', 'mute', 30, 'تكرار'));
select pg_temp.as_('00000000-0000-0000-0000-00000000c001');
select throws_ok($$select send_public_message('رسالة جديدة')$$, '22023', 'chat_muted', 'a muted player cannot write');
select pg_temp.as_('00000000-0000-0000-0000-00000000c003');
select mod_lift_restriction((select v::uuid from t where k = 'ban'));
select pg_temp.as_('00000000-0000-0000-0000-00000000c001');
select lives_ok($$select send_public_message('رجعت')$$, 'after lifting, writing works again');

select * from finish();
rollback;
