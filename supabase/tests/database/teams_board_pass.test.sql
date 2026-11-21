-- Step 23, batch B2: teams by default on the board, even teams, team names,
-- leaders, random joining, and the board's pass rule (only with two teams).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(25);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000c101', 'authenticated', 'authenticated', 'ta@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000c102', 'authenticated', 'authenticated', 'tb@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000c103', 'authenticated', 'authenticated', 'tc@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000c104', 'authenticated', 'authenticated', 'td@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة فرق"}', 996) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فئة فرق"}', 10 from t where k = 'group' returning id)
insert into t select 'cat', id from x;

create or replace function pg_temp.add_q(name text, fmt text, lvl int, answers text[], correct boolean[]) returns uuid
language plpgsql as $$
declare q uuid;
begin
  insert into questions (category_id, format_key, level, prompt, status)
  values ((select v::uuid from t where k = 'cat'), fmt, lvl, name, 'approved') returning id into q;
  insert into question_answers (question_id, position, text, is_correct)
  select q, i, answers[i], correct[i] from generate_subscripts(answers, 1) i;
  insert into question_modes (question_id, mode_id) select q, id from game_modes where key = 'board';
  return q;
end $$;
select pg_temp.add_q('m1', 'mcq', 1, array['أ', 'ب', 'ج', 'د'], array[true, false, false, false]);
select pg_temp.add_q('m2', 'mcq', 2, array['أ', 'ب', 'ج', 'د'], array[true, false, false, false]);
select pg_temp.add_q('m3', 'mcq', 3, array['أ', 'ب', 'ج', 'د'], array[true, false, false, false]);

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;
create or replace function pg_temp.team_of(uid text) returns int language sql as $$
  select team from room_players where room_id = pg_temp.room() and user_id = uid::uuid $$;
create or replace function pg_temp.team_size(tm int) returns int language sql as $$
  select count(*)::int from room_players where room_id = pg_temp.room() and status = 'active' and team = tm $$;
create or replace function pg_temp.ready_all() returns void language plpgsql as $$
declare p record;
begin
  for p in select user_id from room_players where room_id = pg_temp.room() and status = 'active' loop
    perform pg_temp.as_(p.user_id::text);
    perform game_ready(pg_temp.room());
  end loop;
  perform pg_temp.root();
end $$;
create or replace function pg_temp.sides() returns int language sql as $$
  select cardinality(sides) from room_rounds where room_id = pg_temp.room()
     and round = (select round from rooms where id = pg_temp.room()) $$;

-- --- Defaults ------------------------------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000c101');
insert into t values ('code', create_room('board', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'category_count', 1, 'max_players', 4)));
insert into t values ('quick', create_room('quick', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')))));
select pg_temp.root();
insert into t select 'room', id from rooms where code = (select v from t where k = 'code');
select is((select array[teams_enabled::text, team_count::text] from rooms where id = pg_temp.room()),
          array['true', '2'], 'the board starts with two teams');
select is((select teams_enabled from rooms where code = (select v from t where k = 'quick')), false,
          'quick question starts solo');

-- --- Joining fills the smallest team ------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000c101'); select join_room((select v from t where k = 'code'), 'أ');
select pg_temp.as_('00000000-0000-0000-0000-00000000c102'); select join_room((select v from t where k = 'code'), 'ب');
select pg_temp.as_('00000000-0000-0000-0000-00000000c103'); select join_room((select v from t where k = 'code'), 'ج');
select pg_temp.root();
select is(array[pg_temp.team_size(1), pg_temp.team_size(2)], array[2, 1], 'joiners are spread evenly');
select is((select count(*)::int from room_players where room_id = pg_temp.room() and team is null), 0,
          'nobody is left without a team');

-- --- Capacity and free joining ---------------------------------------------------------
-- 4 players max, 2 teams: 2 per team. Team 1 = c101 + c103, team 2 = c102; c103 moves over.
select pg_temp.as_('00000000-0000-0000-0000-00000000c103');
select lives_ok($q$select place_in_team(pg_temp.room(), '00000000-0000-0000-0000-00000000c103', 2)$q$,
                'a player moves to a team with room');
select pg_temp.as_('00000000-0000-0000-0000-00000000c101');
select throws_ok($q$select place_in_team(pg_temp.room(), '00000000-0000-0000-0000-00000000c101', 2)$q$,
                 '22023', 'team_full', 'a full team takes nobody else');

-- --- Leaders and team names ---------------------------------------------------------------
select pg_temp.root();
select is((select game_team_leader(pg_temp.room(), 2)), '00000000-0000-0000-0000-00000000c102'::uuid,
          'with no leader set, the earliest member leads');
select pg_temp.as_('00000000-0000-0000-0000-00000000c103');
select throws_ok($q$select set_team_name(pg_temp.room(), 2, 'الصقور')$q$, '22023', 'not_leader',
                 'only the leader (or the host) names the team');
select pg_temp.as_('00000000-0000-0000-0000-00000000c102');
select lives_ok($q$select set_team_name(pg_temp.room(), 2, '  الصقور  ')$q$, 'the leader names the team');
select pg_temp.root();
select is((select team_names ->> '2' from rooms where id = pg_temp.room()), 'الصقور', 'the name is trimmed and kept');
select pg_temp.as_('00000000-0000-0000-0000-00000000c102');
select throws_ok($q$select set_team_name(pg_temp.room(), 2, repeat('ا', 40))$q$, '22023', 'bad_team_name',
                 'a name over the limit is refused');
select set_team_name(pg_temp.room(), 2, '');
select pg_temp.root();
select is((select team_names ? '2' from rooms where id = pg_temp.room()), false, 'an empty name clears it');

select pg_temp.as_('00000000-0000-0000-0000-00000000c103');
select throws_ok($q$select set_team_leader(pg_temp.room(), '00000000-0000-0000-0000-00000000c103')$q$,
                 '22023', 'not_leader', 'a member cannot make themself leader');
select pg_temp.as_('00000000-0000-0000-0000-00000000c101');
select set_team_leader(pg_temp.room(), '00000000-0000-0000-0000-00000000c103');
select pg_temp.root();
select is((select game_team_leader(pg_temp.room(), 2)), '00000000-0000-0000-0000-00000000c103'::uuid,
          'the host hands the lead to another member');

-- --- Random joining ------------------------------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000c102');
select throws_ok($q$select shuffle_teams(pg_temp.room())$q$, '42501', null, 'only the host shuffles');
select throws_ok($q$select set_team_join(pg_temp.room(), 'random')$q$, '42501', null, 'only the host sets joining');
select pg_temp.as_('00000000-0000-0000-0000-00000000c101');
select set_team_join(pg_temp.room(), 'random');
select pg_temp.root();
select is(array[pg_temp.team_size(1) + pg_temp.team_size(2), abs(pg_temp.team_size(1) - pg_temp.team_size(2))],
          array[3, 1], 'random joining shuffles everyone into even teams');
select pg_temp.as_('00000000-0000-0000-0000-00000000c102');
select throws_ok(format($q$select place_in_team(pg_temp.room(), '00000000-0000-0000-0000-00000000c102', %s)$q$,
                        3 - pg_temp.team_of('00000000-0000-0000-0000-00000000c102')),
                 '22023', 'teams_random', 'with random joining players cannot move themselves');

-- --- Whether the question passes --------------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000c101');
select is((room_state(pg_temp.room()) ->> 'question_passes')::boolean, true, 'two teams: the question passes');
select set_teams(pg_temp.room(), false);
select is((room_state(pg_temp.room()) ->> 'question_passes')::boolean, false, 'solo: it does not');
select pg_temp.root();
update rooms set teams_enabled = true, team_count = 3 where id = pg_temp.room();
select pg_temp.as_('00000000-0000-0000-0000-00000000c101');
select is((room_state(pg_temp.room()) ->> 'question_passes')::boolean, false, 'three teams: it does not');

-- set_teams spreads everyone again
select set_teams(pg_temp.room(), true, 2);
select pg_temp.root();
select is((select count(*)::int from room_players where room_id = pg_temp.room() and team is null), 0,
          'turning teams on spreads everyone');

-- --- The board in play ------------------------------------------------------------------------
-- Solo: the cell's question belongs to one side only.
select pg_temp.as_('00000000-0000-0000-0000-00000000c101');
select set_teams(pg_temp.room(), false);
select pg_temp.root();
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
select pg_temp.ready_all();
select is(pg_temp.sides(), 1, 'solo board: no side receives a passed question');

-- Two teams: the other team receives it.
select pg_temp.as_('00000000-0000-0000-0000-00000000c101');
insert into t values ('code2', create_room('board', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'category_count', 1)));
select pg_temp.root();
update t set v = (select id::text from rooms where code = (select v from t where k = 'code2')) where k = 'room';
select pg_temp.as_('00000000-0000-0000-0000-00000000c101'); select join_room((select v from t where k = 'code2'), 'أ');
select pg_temp.as_('00000000-0000-0000-0000-00000000c102'); select join_room((select v from t where k = 'code2'), 'ب');
select pg_temp.root();
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
select pg_temp.ready_all();
select is(pg_temp.sides(), 2, 'two teams: the other team receives a passed question');

-- The dashboard switch brings back passing in solo.
select pg_temp.as_('00000000-0000-0000-0000-00000000c101');
insert into t values ('code3', create_room('board', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'category_count', 1)));
select pg_temp.root();
update game_modes set params = params || '{"board_pass_two_teams_only": false}'::jsonb where key = 'board';
update t set v = (select id::text from rooms where code = (select v from t where k = 'code3')) where k = 'room';
update rooms set teams_enabled = false where id = pg_temp.room();
select pg_temp.as_('00000000-0000-0000-0000-00000000c101'); select join_room((select v from t where k = 'code3'), 'أ');
select pg_temp.as_('00000000-0000-0000-0000-00000000c102'); select join_room((select v from t where k = 'code3'), 'ب');
select pg_temp.root();
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
select pg_temp.ready_all();
select is(pg_temp.sides(), 2, 'with the switch off, a solo question passes again');

select * from finish();
rollback;
