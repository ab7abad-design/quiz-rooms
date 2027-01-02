-- Top ten counting mistakes (owner 2026-12-12): with count_wrong_only only wrong
-- guesses use up the allowance; correct ones cost nothing.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(11);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000e101', 'authenticated', 'authenticated', 'ma@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000e102', 'authenticated', 'authenticated', 'mb@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000e103', 'authenticated', 'authenticated', 'mc@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة توب"}', 998) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فواكه"}', 10 from t where k = 'group' returning id)
insert into t select 'cat', id from x;

create or replace function pg_temp.add_q(name text, prompt text) returns uuid
language plpgsql as $$
declare q uuid;
begin
  insert into questions (category_id, format_key, prompt, status)
  values ((select v::uuid from t where k = 'cat'), 'top_ten', prompt, 'approved') returning id into q;
  insert into question_answers (question_id, position, text, is_correct)
  select q, i, (array['تفاح', 'موز', 'برتقال', 'عنب', 'مانجو', 'فراولة', 'بطيخ', 'رمان', 'تين', 'كيوي'])[i], true
    from generate_series(1, 10) i;
  insert into question_modes (question_id, mode_id) select q, id from game_modes where key = 'by_format';
  insert into t values (name, q);
  return q;
end $$;
select pg_temp.add_q('q1', 'أشهر الفواكه 1');
select pg_temp.add_q('q2', 'أشهر الفواكه 2');
select pg_temp.add_q('q3', 'أشهر الفواكه 3');

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;
create or replace function pg_temp.a() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000e101') $$;
create or replace function pg_temp.b() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000e102') $$;
create or replace function pg_temp.c() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000e103') $$;
create or replace function pg_temp.ready_all() returns void language plpgsql as $$
declare p record;
begin
  for p in select user_id from room_players where room_id = pg_temp.room() and status = 'active' loop
    perform pg_temp.as_(p.user_id::text);
    perform game_ready(pg_temp.room());
  end loop;
  perform pg_temp.root();
end $$;
create or replace function pg_temp.expire() returns void language plpgsql as $$
begin
  update rooms set phase_deadline = now() - interval '1 second' where id = pg_temp.room();
  perform pg_temp.a(); perform game_advance(pg_temp.room());
  perform pg_temp.root();
end $$;
create or replace function pg_temp.phase() returns text language sql as $$ select phase from rooms where id = pg_temp.room() $$;
create or replace function pg_temp.new_room(rounds int) returns void language plpgsql as $$
declare v_code text;
begin
  perform pg_temp.a();
  v_code := create_room('by_format', jsonb_build_object('format_key', 'top_ten',
    'group_ids', jsonb_build_array((select v from t where k = 'group')), 'rounds', rounds));
  perform pg_temp.root();
  delete from t where k in ('room', 'code');
  insert into t values ('code', v_code);
  insert into t select 'room', id from rooms where rooms.code = v_code;
  perform pg_temp.a(); perform join_room(v_code, 'أ');
  perform pg_temp.b(); perform join_room(v_code, 'ب');
  perform pg_temp.root();
end $$;

select is((select (game_format_params(id, 'top_ten') ->> 'count_wrong_only')::boolean from game_modes where key = 'by_format'),
          true, 'حسب النمط counts mistakes by default');
select is((select (game_format_params(id, 'top_ten') ->> 'count_wrong_only')::boolean from game_modes where key = 'quick'),
          false, 'quick question keeps its one answer');
update game_modes set params = params || '{"top_ten_attempts": 3, "top_ten_lock": false}' where key = 'by_format';

-- --- Solo: three mistakes ----------------------------------------------------------------
select pg_temp.new_room(1);
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
select pg_temp.ready_all(); select pg_temp.ready_all(); select pg_temp.ready_all();
update room_rounds set opens_at = now() where room_id = pg_temp.room();
select pg_temp.a();
select game_answer(pg_temp.room(), '{"text": "تفاح"}');
select game_answer(pg_temp.room(), '{"text": "موز"}');
select game_answer(pg_temp.room(), '{"text": "برتقال"}');
select game_answer(pg_temp.room(), '{"text": "سيارة"}');
select game_answer(pg_temp.room(), '{"text": "قلم"}');
select is((game_state(pg_temp.room()) -> 'me' ->> 'finished')::boolean, false,
          'three right and two wrong: still playing (five guesses)');
select is(game_answer(pg_temp.room(), '{"text": "عنب"}') ->> 'result', 'correct', 'a fourth right one still counts');
select game_answer(pg_temp.room(), '{"text": "باب"}');
select is((game_state(pg_temp.room()) -> 'me' ->> 'finished')::boolean, true, 'the third mistake ends it');
select pg_temp.root();
select is((select cardinality(found) from room_answers where room_id = pg_temp.room()
            and user_id = '00000000-0000-0000-0000-00000000e101'), 4, 'four answers found');

-- --- Solo: ten total answers is the independent upper bound -------------------------------
select pg_temp.new_room(1);
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
select pg_temp.ready_all(); select pg_temp.ready_all(); select pg_temp.ready_all();
update room_rounds set opens_at = now() where room_id = pg_temp.room();
select pg_temp.a();
select game_answer(pg_temp.room(), '{"text": "تفاح"}');
select game_answer(pg_temp.room(), '{"text": "موز"}');
select game_answer(pg_temp.room(), '{"text": "برتقال"}');
select game_answer(pg_temp.room(), '{"text": "عنب"}');
select game_answer(pg_temp.room(), '{"text": "مانجو"}');
select game_answer(pg_temp.room(), '{"text": "فراولة"}');
select game_answer(pg_temp.room(), '{"text": "بطيخ"}');
select game_answer(pg_temp.room(), '{"text": "رمان"}');
select game_answer(pg_temp.room(), '{"text": "تين"}');
select game_answer(pg_temp.room(), '{"text": "سيارة"}');
select is((game_state(pg_temp.room()) -> 'me' ->> 'finished')::boolean, true,
          'the tenth total answer ends the player even with fewer than three mistakes');
select is((game_state(pg_temp.room()) -> 'me' ->> 'attempts')::int, 10,
          'the independent answer limit is ten');
select pg_temp.root();

-- --- Teams: only mistakes use the shared tries ------------------------------------------------
select pg_temp.new_room(1);
select pg_temp.c(); select join_room((select v from t where k = 'code'), 'ج');
select pg_temp.root();
update rooms set teams_enabled = true where id = pg_temp.room();
update room_players set team = case when user_id = '00000000-0000-0000-0000-00000000e101' then 1 else 2 end
 where room_id = pg_temp.room();
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
select pg_temp.ready_all(); select pg_temp.ready_all(); select pg_temp.ready_all();
update room_rounds set team_order = '{1,2}', turn = 1, opens_at = now() where room_id = pg_temp.room();
select pg_temp.a();
select game_answer(pg_temp.room(), '{"text": "تفاح"}');
select game_answer(pg_temp.room(), '{"text": "موز"}');
select is((game_state(pg_temp.room()) -> 'turn' ->> 'attempts_left')::int, 5, 'right answers cost the team nothing');
select game_answer(pg_temp.room(), '{"text": "سيارة"}');
select is((game_state(pg_temp.room()) -> 'turn' ->> 'attempts_left')::int, 4, 'a mistake costs one');
select game_answer(pg_temp.room(), '{"text": "قلم"}');
select game_answer(pg_temp.room(), '{"text": "باب"}');
select game_answer(pg_temp.room(), '{"text": "نافذة"}');
select game_answer(pg_temp.room(), '{"text": "كرسي"}');
select pg_temp.root();
select is((select turn from room_rounds where room_id = pg_temp.room()), 2, 'five mistakes: the question passes on');

select * from finish();
rollback;
