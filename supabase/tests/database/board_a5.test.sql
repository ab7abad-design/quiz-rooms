-- Step 23, A5: questions per board level, who won each tile, and the board's
-- lifeline rules.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(22);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000a501', 'authenticated', 'authenticated', 'b5a@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000a502', 'authenticated', 'authenticated', 'b5b@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة أ٥"}', 993) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "كاملة"}', 10 from t where k = 'group' returning id)
insert into t select 'full', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "سؤال لكل مستوى"}', 20 from t where k = 'group' returning id)
insert into t select 'single', id from x;

create or replace function pg_temp.add_q(cat text, lvl int) returns void language plpgsql as $$
declare q uuid;
begin
  insert into questions (category_id, format_key, level, prompt, status)
  values ((select v::uuid from t where k = cat), 'mcq', lvl,
          'سؤال أ٥ ' || gen_random_uuid(), 'approved') returning id into q;
  insert into question_answers (question_id, position, text, is_correct)
  select q, i, case when i = 1 then 'صحيح' else 'غلط ' || i end, i = 1 from generate_series(1, 4) i;
  insert into question_modes (question_id, mode_id) select q, id from game_modes where key = 'board';
end $$;

-- «كاملة»: 3 questions at level 1 (a spare), 2 at 2 and 3. The other: one each.
select pg_temp.add_q('full', 1) from generate_series(1, 3);
select pg_temp.add_q('full', 2) from generate_series(1, 2);
select pg_temp.add_q('full', 3) from generate_series(1, 2);
select pg_temp.add_q('single', i) from generate_series(1, 3) i;

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.a() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000a501') $$;
create or replace function pg_temp.b() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000a502') $$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;
create or replace function pg_temp.full_cat() returns uuid language sql as $$ select v::uuid from t where k = 'full' $$;
create or replace function pg_temp.ready_both() returns void language plpgsql as $$
begin
  perform pg_temp.a(); perform game_ready(pg_temp.room());
  perform pg_temp.b(); perform game_ready(pg_temp.room());
  perform pg_temp.root();
end $$;
create or replace function pg_temp.choice(ok boolean) returns jsonb language sql security definer as $$
  select jsonb_build_object('choice', qa.id)
    from question_answers qa
    join room_answers a on a.question_id = qa.question_id
   where a.room_id = pg_temp.room() and a.round = (select round from rooms where id = pg_temp.room())
     and a.user_id = (select auth.uid()) and qa.is_correct = ok
   limit 1
$$;
create or replace function pg_temp.cell(lvl int, n int) returns room_board language sql as $$
  select * from room_board where room_id = pg_temp.room() and category_id = pg_temp.full_cat() and level = lvl and slot = n
$$;
create or replace function pg_temp.new_room() returns void language plpgsql as $$
declare rcode text;
begin
  perform pg_temp.a();
  rcode := create_room('board', jsonb_build_object(
    'group_ids', jsonb_build_array((select v from t where k = 'group')), 'category_count', 2, 'lifelines', true));
  perform join_room(rcode, 'أ');
  perform pg_temp.b();
  perform join_room(rcode, 'ب');
  perform pg_temp.root();
  delete from t where k = 'room';
  insert into t select 'room', id from rooms where code = rcode;
  update rooms set teams_enabled = true, team_count = 2 where id = pg_temp.room();
  update room_players set team = case when user_id = '00000000-0000-0000-0000-00000000a501' then 1 else 2 end
   where room_id = pg_temp.room();
  update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
  update rooms set board_order = '{1,2}' where id = pg_temp.room();
end $$;

select ok((select params ? 'board_questions_per_level' from game_modes where key = 'board'),
          'the board mode has the setting');

-- --- One question per level --------------------------------------------------------
update game_modes set params = params || '{"board_questions_per_level": 1}'::jsonb where key = 'board';
select pg_temp.new_room();
select is((select count(*)::int from room_board where room_id = pg_temp.room()), 6,
          'one per level: both categories, three tiles each');

-- --- Two questions per level -------------------------------------------------------
update game_modes set params = params || '{"board_questions_per_level": 2}'::jsonb where key = 'board';
select pg_temp.new_room();
select is((select count(*)::int from room_board where room_id = pg_temp.room() and category_id = pg_temp.full_cat()), 6,
          'two per level: six tiles for a category');
select is((select count(distinct category_id)::int from room_board where room_id = pg_temp.room()), 1,
          'a category with one question per level is not complete');
select is((select total_rounds from rooms where id = pg_temp.room()), 6, 'one round per tile');

select pg_temp.ready_both();
select pg_temp.a();
select is((game_state(pg_temp.room()) -> 'board' ->> 'per_level')::int, 2, 'the state says two per level');
select ok(jsonb_array_length(game_state(pg_temp.room()) -> 'board_lifelines') > 0,
          'the board lists my lifelines');

-- --- Turn 1: team 1 takes the second 300 tile --------------------------------------
select game_board_pick(pg_temp.room(), pg_temp.full_cat(), 1, 2);
select pg_temp.root();
select is((pg_temp.cell(1, 2)).state, 'used', 'the tapped tile is the one taken');
select is((pg_temp.cell(1, 1)).state, 'open', 'its twin stays open');

select pg_temp.b();
select throws_ok($$select game_use_lifeline(pg_temp.room(), 'double')$$, '22023', 'lifeline_unavailable',
                 'no lifeline for the side that is not on turn');
select pg_temp.a();
select ok(exists (select 1 from jsonb_array_elements(game_state(pg_temp.room()) -> 'lifelines') l
                   where l ->> 'key' = 'swap_question'), 'a spare question at the level: swap is offered');
select lives_ok($$select game_use_lifeline(pg_temp.room(), 'swap_question')$$, 'the side on turn swaps');
select pg_temp.root();
select is((select q.level from room_answers a join questions q on q.id = a.question_id
            where a.room_id = pg_temp.room() and a.round = 1 and a.user_id = '00000000-0000-0000-0000-00000000a501'), 1,
          'the swapped question has the tile''s level');
select pg_temp.ready_both();
select pg_temp.a();
select game_answer(pg_temp.room(), pg_temp.choice(true));
select pg_temp.root();
select is((pg_temp.cell(1, 2)).winner, '1', 'the tile keeps the team that won it');
select pg_temp.a();
select is((select c ->> 'winner' from jsonb_array_elements(game_state(pg_temp.room()) -> 'board' -> 'cells') c
            where (c ->> 'current')::boolean), '1', 'the state marks the tile just played, with its winner');
select pg_temp.root();

-- --- Turn 2: team 2 fails, the question passes, team 1 fails: burned ----------------
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.a();
select throws_ok($$select game_board_pick(pg_temp.room(), pg_temp.full_cat(), 1, 2)$$, '22023', 'not_your_turn',
                 'the turn went to the other team');
select pg_temp.b();
select throws_ok($$select game_board_pick(pg_temp.room(), pg_temp.full_cat(), 1, 2)$$, '22023', 'cell_taken',
                 'a taken tile cannot be taken again');
select game_board_pick(pg_temp.room(), pg_temp.full_cat(), 2);
select pg_temp.root();
select is((pg_temp.cell(2, 1)).state, 'used', 'with no slot given the first open tile is taken');
select pg_temp.b();
select ok(not exists (select 1 from jsonb_array_elements(game_state(pg_temp.room()) -> 'lifelines') l
                       where l ->> 'key' = 'swap_question'), 'no spare question at the level: no swap');
select pg_temp.ready_both();
select pg_temp.b();
select game_answer(pg_temp.room(), pg_temp.choice(false));
select pg_temp.root();
select is((select turn from room_rounds where room_id = pg_temp.room() and round = 2), 2, 'the question passes');
select pg_temp.a();
select game_answer(pg_temp.room(), pg_temp.choice(false));
select pg_temp.root();
select is((pg_temp.cell(2, 1)).winner, null, 'nobody scored: the tile is burned');

select is((select count(distinct question_id)::int from room_rounds where room_id = pg_temp.room()), 2,
          'two tiles, two different questions');

select * from finish();
rollback;
