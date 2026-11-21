-- Step 23, batch B3: lifelines per room, play again, question ratings and
-- awards.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(20);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000e101', 'authenticated', 'authenticated', 'ra@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000e102', 'authenticated', 'authenticated', 'rb@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000e103', 'authenticated', 'authenticated', 'rc@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة إضافات"}', 994) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فئة إضافات"}', 10 from t where k = 'group' returning id)
insert into t select 'cat', id from x;
with x as (insert into questions (category_id, format_key, level, prompt, status)
  select v::uuid, 'typed', 1, 'سؤال 1', 'approved' from t where k = 'cat' returning id)
insert into t select 'q1', id from x;
with x as (insert into questions (category_id, format_key, level, prompt, status)
  select v::uuid, 'typed', 1, 'سؤال 2', 'approved' from t where k = 'cat' returning id)
insert into t select 'q2', id from x;

create or replace function pg_temp.as_(n int) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-0000-0000-00000000e10' || n, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.uid(n int) returns uuid language sql as $$
  select ('00000000-0000-0000-0000-00000000e10' || n)::uuid $$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;
create or replace function pg_temp.q(k text) returns uuid language sql as $$ select v::uuid from t where t.k = q.k $$;

-- --- Lifelines per room -----------------------------------------------------------------
select pg_temp.as_(1);
select throws_ok($q$select create_room('quick', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'lifelines', true,
  'lifeline_keys', jsonb_build_array('no_such_lifeline')))$q$, '22023', 'bad_lifelines', 'unknown lifelines are refused');
select throws_ok($q$select create_room('quick', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'lifelines', true, 'lifeline_uses', 99))$q$,
  '22023', 'bad_lifeline_uses', 'uses above the maximum are refused');
insert into t values ('code', create_room('quick', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'lifelines', true,
  'lifeline_keys', jsonb_build_array('double', 'extra_time'), 'lifeline_uses', 1)));
insert into t values ('code_all', create_room('quick', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'lifelines', true)));
select pg_temp.root();
insert into t select 'room', id from rooms where code = (select v from t where k = 'code');
select is((select array[array_to_string(array(select unnest(lifeline_keys) order by 1), ','), lifeline_uses::text]
             from rooms where id = pg_temp.room()),
          array['double,extra_time', '1'], 'the room keeps the chosen lifelines and uses');
select is((select array[(lifeline_keys is null)::text, lifeline_uses::text] from rooms
            where code = (select v from t where k = 'code_all')),
          array['true', '3'], 'no choice: all lifelines, default uses');

-- game_lifeline_ok follows the room's choice and its use count
select pg_temp.as_(1); select join_room((select v from t where k = 'code'), 'أ');
select pg_temp.as_(2); select join_room((select v from t where k = 'code'), 'ب');
select pg_temp.as_(3); select join_room((select v from t where k = 'code'), 'ج');
select pg_temp.root();
insert into room_rounds (room_id, round, question_id, format_key, scoring_key, opens_at)
values (pg_temp.room(), 1, pg_temp.q('q1'), 'typed', 'correct', now() - interval '20 seconds'),
       (pg_temp.room(), 2, pg_temp.q('q2'), 'typed', 'correct', now() - interval '10 seconds');
select ok(game_lifeline_ok((select r from rooms r where id = pg_temp.room()),
                           (select x from room_rounds x where room_id = pg_temp.room() and round = 1),
                           pg_temp.uid(1), 'double'), 'a chosen lifeline is offered');
select ok(not game_lifeline_ok((select r from rooms r where id = pg_temp.room()),
                               (select x from room_rounds x where room_id = pg_temp.room() and round = 1),
                               pg_temp.uid(1), 'hint'), 'a lifeline the room left out is not');
-- c101 used one lifeline in round 1: with 1 use per match, none is left for round 2.
insert into room_answers (room_id, round, user_id, question_id, lifeline, correct, answered_at, points, scored) values
  (pg_temp.room(), 1, pg_temp.uid(1), pg_temp.q('q1'), 'double', true,  now() - interval '18 seconds', 100, true),
  (pg_temp.room(), 1, pg_temp.uid(2), pg_temp.q('q1'), null,     true,  now() - interval '15 seconds', 100, true),
  (pg_temp.room(), 1, pg_temp.uid(3), pg_temp.q('q1'), null,     false, now() - interval '12 seconds', 0,   true),
  (pg_temp.room(), 2, pg_temp.uid(1), pg_temp.q('q2'), null,     false, now() - interval '5 seconds',  0,   true),
  (pg_temp.room(), 2, pg_temp.uid(2), pg_temp.q('q2'), null,     false, now() - interval '5 seconds',  0,   true),
  (pg_temp.room(), 2, pg_temp.uid(3), pg_temp.q('q2'), null,     true,  now() - interval '9 seconds',  300, true);
select ok(not game_lifeline_ok((select r from rooms r where id = pg_temp.room()),
                               (select x from room_rounds x where room_id = pg_temp.room() and round = 2),
                               pg_temp.uid(1), 'extra_time'), 'the match''s uses are spent');
select pg_temp.as_(1);
select is((room_state(pg_temp.room()) ->> 'lifeline_uses_left')::int, 0, 'the room shows none left');

-- --- Awards ---------------------------------------------------------------------------------
select pg_temp.root();
update rooms set status = 'finished', finished_at = now(), round = 2 where id = pg_temp.room();
select pg_temp.as_(1);
select is((select a ->> 'user_id' from jsonb_array_elements(game_awards(pg_temp.room())) a where a ->> 'key' = 'fastest'),
          pg_temp.uid(3)::text, 'fastest: the quickest correct answers (1 s against 2 s and 5 s)');
select is((select a ->> 'user_id' from jsonb_array_elements(game_awards(pg_temp.room())) a where a ->> 'key' = 'climber'),
          pg_temp.uid(3)::text, 'climber: last after round 1, first at the end');
select is((select (a ->> 'correct')::int from jsonb_array_elements(game_awards(pg_temp.room())) a where a ->> 'key' = 'accurate'),
          1, 'accurate: most correct answers');
select pg_temp.root();
update app_settings set value = '["fastest"]' where key = 'awards.enabled';
select pg_temp.as_(1);
select is(jsonb_array_length(game_awards(pg_temp.room())), 1, 'the dashboard chooses which awards show');

-- --- Ratings ----------------------------------------------------------------------------------
select throws_ok($q$select rate_question(pg_temp.q('q1'), 5)$q$, '22023', 'bad_rating', 'only 👍 or 👎');
select is(rate_match(pg_temp.room(), -1), 2, 'rating the match rates each question asked');
select pg_temp.as_(2);
select rate_question(pg_temp.q('q1'), 1);
select pg_temp.root();
select is((select array[rating_up, rating_down] from questions where id = pg_temp.q('q1')), array[1, 1],
          'the question counts 👍 and 👎');
delete from room_answers where user_id = pg_temp.uid(3) and round = 2;
select pg_temp.as_(3);
select throws_ok($q$select rate_question(pg_temp.q('q2'), 1)$q$, '22023', 'not_played',
                 'a question you were not asked cannot be rated');

-- --- Play again ---------------------------------------------------------------------------------
select pg_temp.as_(1);
select is(play_again(pg_temp.room()), false, 'one of three agreed: still finished');
select pg_temp.as_(2); select play_again(pg_temp.room());
select pg_temp.as_(3);
select is(play_again(pg_temp.room()), true, 'everyone agreed: the room starts over');
select pg_temp.root();
select is((select array[status, round::text] from rooms where id = pg_temp.room()), array['waiting', '0'],
          'back to waiting, round 0');
select is((select count(*)::int from room_answers where room_id = pg_temp.room()) +
          (select count(*)::int from room_players where room_id = pg_temp.room() and status = 'active'),
          3, 'the old answers are gone, the same three players stay');

select * from finish();
rollback;
