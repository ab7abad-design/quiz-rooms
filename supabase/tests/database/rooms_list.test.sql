-- Step 23, A2: room names, the list with private and playing rooms, and
-- «دخول سريع» (quick join).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(12);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000e101', 'authenticated', 'authenticated', 'ra@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000e102', 'authenticated', 'authenticated', 'rb@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000e103', 'authenticated', 'authenticated', 'rc@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

-- A mode nobody else uses, so real rooms on the server never interfere.
with x as (insert into game_modes
  select (jsonb_populate_record(null::game_modes, to_jsonb(q) || jsonb_build_object(
    'id', gen_random_uuid(), 'key', 'list_test', 'sort', 999))).*
    from game_modes q where q.key = 'quick' returning id)
insert into t select 'mode', id from x;
insert into mode_components (mode_id, component_kind, component_key, enabled)
  select (select v::uuid from t where k = 'mode'), component_kind, component_key, enabled
    from mode_components where mode_id = (select id from game_modes where key = 'quick');
with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة القائمة"}', 994) returning id)
insert into t select 'group', id from x;

create or replace function pg_temp.as_(n int) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-0000-0000-00000000e10' || n, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.make(n int, extra jsonb) returns text language plpgsql as $$
declare rcode text;
begin
  perform pg_temp.as_(n);
  rcode := create_room('list_test',
    jsonb_build_object('group_ids', jsonb_build_array((select v from t where k = 'group'))) || extra);
  perform join_room(rcode, 'مضيف ' || n);
  perform pg_temp.root();
  return rcode;
end $$;

-- Names
select pg_temp.as_(1);
select throws_ok($$ select create_room('list_test', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')),
  'name', repeat('ا', 40))) $$, '22023', 'bad_room_name', 'a too long room name is refused');
select pg_temp.root();

insert into t values ('public', pg_temp.make(1, '{"name": "  غرفة   الأبطال "}'));
insert into t values ('private', pg_temp.make(2, '{"is_private": true}'));

select is((select name from rooms where code = (select v from t where k = 'public')), 'غرفة الأبطال',
  'the name is trimmed and spaces squeezed');

-- The list
select pg_temp.as_(3);
select is((select count(*)::int from list_rooms('list_test')), 2, 'private rooms are listed too');
select is((select code from list_rooms('list_test') where is_private), null, 'a private room never shows its code');
select is((select code from list_rooms('list_test') where not is_private), (select v from t where k = 'public'),
  'a public room shows its code');
select is((select group_names -> 0 ->> 'ar' from list_rooms('list_test') limit 1), 'مجموعة القائمة',
  'cards carry the group names');
select is((select host_gold from list_rooms('list_test') limit 1), false, 'a normal host is not gold');

-- Quick join picks the open public room (never the private one).
select is(quick_join_code('list_test'), (select v from t where k = 'public'), 'quick join finds the public room');
select pg_temp.root();

-- A playing room moves to the bottom with no code.
update rooms set status = 'playing', round = 2, total_rounds = 5 where code = (select v from t where k = 'public');
select pg_temp.as_(3);
select is((select array_agg(status) from list_rooms('list_test')), array['waiting', 'playing'],
  'rooms already playing come last');
select is((select code from list_rooms('list_test') where status = 'playing'), null, 'a playing room has no code');
select throws_ok($$ select quick_join_code('list_test') $$, '22023', 'no_rooms',
  'with no open public room, quick join says so');

-- The host cannot quick-join their own room.
select pg_temp.root();
update rooms set status = 'waiting' where code = (select v from t where k = 'public');
select pg_temp.as_(1);
select throws_ok($$ select quick_join_code('list_test') $$, '22023', 'no_rooms',
  'quick join skips rooms I am already in');
select pg_temp.root();

select * from finish();
rollback;
