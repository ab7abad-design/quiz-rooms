-- Step 23, batch B1: the start countdown (N ready, one per team, reset on
-- join), the host's kick before the start and votes after it, «start now»,
-- and the per-mode category limit.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(21);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000d101', 'authenticated', 'authenticated', 'la@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000d102', 'authenticated', 'authenticated', 'lb@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000d103', 'authenticated', 'authenticated', 'lc@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000d104', 'authenticated', 'authenticated', 'ld@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة انتظار"}', 995) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فئة أ"}', 10 from t where k = 'group' returning id)
insert into t select 'cat1', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فئة ب"}', 20 from t where k = 'group' returning id)
insert into t select 'cat2', id from x;

create or replace function pg_temp.as_(n int) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-0000-0000-00000000d10' || n, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.uid(n int) returns uuid language sql as $$
  select ('00000000-0000-0000-0000-00000000d10' || n)::uuid $$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;
create or replace function pg_temp.cat(k text) returns uuid language sql as $$ select v::uuid from t where t.k = cat.k $$;
create or replace function pg_temp.deadline() returns timestamptz language sql as $$
  select ready_deadline from rooms where id = pg_temp.room() $$;
create or replace function pg_temp.new_room(mode text) returns void language plpgsql as $$
declare rcode text;
begin
  perform pg_temp.as_(1);
  rcode := create_room(mode, jsonb_build_object('group_ids', jsonb_build_array((select v from t where k = 'group'))));
  perform pg_temp.root();
  delete from t where k in ('room', 'code');
  insert into t select 'room', id from rooms where rooms.code = rcode;
  insert into t values ('code', rcode);
end $$;
create or replace function pg_temp.enter(n int) returns void language plpgsql as $$
begin
  perform pg_temp.as_(n);
  perform join_room((select v from t where k = 'code'), 'لاعب ' || n);
  perform pg_temp.root();
end $$;
create or replace function pg_temp.ready(n int) returns void language plpgsql as $$
begin
  perform pg_temp.as_(n);
  perform pick_categories(pg_temp.room(), array[pg_temp.cat('cat1')]);
  perform set_ready(pg_temp.room(), true);
  perform pg_temp.root();
end $$;

-- --- Countdown: N ready (solo) ------------------------------------------------------
select pg_temp.new_room('quick');
select pg_temp.enter(1); select pg_temp.enter(2); select pg_temp.enter(3);
select pg_temp.ready(1);
select is(pg_temp.deadline(), null, 'one ready of three: no countdown (needs 2)');
select pg_temp.ready(2);
select isnt(pg_temp.deadline(), null, 'two ready: the countdown runs');
select ok(pg_temp.deadline() between now() + interval '29 seconds' and now() + interval '31 seconds',
          'it lasts the mode''s lobby_countdown_ms (30 s)');
select pg_temp.as_(2); select set_ready(pg_temp.room(), false); select pg_temp.root();
select is(pg_temp.deadline(), null, 'back under 2 ready: the countdown stops');

-- --- A newcomer restarts it, up to the mode's limit ---------------------------------
select pg_temp.ready(2);
update rooms set ready_deadline = now() + interval '5 seconds' where id = pg_temp.room();
select pg_temp.enter(4);
select ok(pg_temp.deadline() > now() + interval '25 seconds', 'a newcomer restarts the countdown');
select is((select countdown_resets from rooms where id = pg_temp.room()), 1, 'and it is counted');
update game_modes set params = params || '{"lobby_reset_on_join": false}'::jsonb where key = 'quick';
select pg_temp.as_(4); select leave_room(pg_temp.room()); select pg_temp.root();
update rooms set ready_deadline = now() + interval '5 seconds' where id = pg_temp.room();
select pg_temp.enter(4);
select ok(pg_temp.deadline() < now() + interval '6 seconds', 'with the switch off, joining keeps the countdown');
update game_modes set params = params || '{"lobby_reset_on_join": true}'::jsonb where key = 'quick';

-- --- Countdown runs out: the game starts ------------------------------------------
update rooms set ready_deadline = now() - interval '1 second' where id = pg_temp.room();
select pg_temp.as_(1); select advance_room(pg_temp.room()); select pg_temp.root();
select is((select status from rooms where id = pg_temp.room()), 'playing', 'the countdown ran out: the game starts');

-- --- After the start: kicks are by vote ------------------------------------------
select pg_temp.as_(1);
select throws_ok($$select host_kick(pg_temp.room(), pg_temp.uid(2))$$, '22023', 'kick_by_vote',
                 'after the start the host cannot kick alone');
select vote_kick(pg_temp.room(), pg_temp.uid(4));
select pg_temp.as_(2); select vote_kick(pg_temp.room(), pg_temp.uid(4));
select pg_temp.as_(3); select vote_kick(pg_temp.room(), pg_temp.uid(4));
select pg_temp.root();
select is((select status from room_players where room_id = pg_temp.room() and user_id = pg_temp.uid(4)), 'kicked',
          'after the start a vote kicks');

-- --- Teams: a ready player in every team -------------------------------------------
select pg_temp.new_room('quick');
select pg_temp.enter(1); select pg_temp.enter(2); select pg_temp.enter(3); select pg_temp.enter(4);
select pg_temp.as_(1); select set_teams(pg_temp.room(), true, 2); select pg_temp.root();
-- Everyone joined in this one transaction (same join time), so place them
-- explicitly: 1 and 3 in team 1, 2 and 4 in team 2.
update room_players set team = case when user_id in (pg_temp.uid(1), pg_temp.uid(3)) then 1 else 2 end
 where room_id = pg_temp.room();
update rooms set team_count = 3 where id = pg_temp.room();
select pg_temp.as_(1); select pick_categories(pg_temp.room(), array[pg_temp.cat('cat1')]);
select throws_ok($$select set_ready(pg_temp.room(), true)$$, '22023', 'teams_unbalanced', 'no ready while a team is empty');
select throws_ok($$select start_now(pg_temp.room())$$, '22023', 'teams_unbalanced', 'no early start while a team is empty');
select pg_temp.root();
update rooms set team_count = 2 where id = pg_temp.room();
select pg_temp.ready(1); select pg_temp.ready(3);
select is(pg_temp.deadline(), null, 'two ready in the same team: no countdown');
select pg_temp.ready(2);
select isnt(pg_temp.deadline(), null, 'a ready player in each team: the countdown runs');

-- --- «Start now» -------------------------------------------------------------------
select pg_temp.as_(2);
select throws_ok($$select start_now(pg_temp.room())$$, '42501', null, 'only the host starts early');
select pg_temp.root();
update game_modes set params = params || '{"lobby_early_start": false}'::jsonb where key = 'quick';
select pg_temp.as_(1);
select throws_ok($$select start_now(pg_temp.room())$$, '22023', 'early_start_off', 'the mode can switch it off');
select pg_temp.root();
update game_modes set params = params || '{"lobby_early_start": true}'::jsonb where key = 'quick';
select pg_temp.as_(1);
select lives_ok($$select start_now(pg_temp.room())$$, 'the host starts early');
select pg_temp.root();
select is((select status from rooms where id = pg_temp.room()), 'playing', 'the game is on without everyone ready');

-- --- Category limit per mode ---------------------------------------------------------
select pg_temp.new_room('quick');
select pg_temp.enter(1);
select pg_temp.as_(1);
select throws_ok($$select pick_categories(pg_temp.room(), array[pg_temp.cat('cat1'), pg_temp.cat('cat2')])$$,
                 '22023', 'too_many_picks', 'default: one category each');
select pg_temp.root();
update game_modes set params = params || '{"lobby_category_limit": 2}'::jsonb where key = 'quick';
select pg_temp.as_(1);
select lives_ok($$select pick_categories(pg_temp.room(), array[pg_temp.cat('cat1'), pg_temp.cat('cat2')])$$,
                'the dashboard raises the limit');
select is((room_state(pg_temp.room()) ->> 'pick_quota')::int, 2, 'and the room shows it');
select pg_temp.root();

select * from finish();
rollback;
