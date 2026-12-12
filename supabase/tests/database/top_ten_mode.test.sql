-- Top ten mode: solo locks with live reveal, the rule card only once, and
-- teams taking turns with shared attempts.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(15);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000a101', 'authenticated', 'authenticated', 'ta@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000a102', 'authenticated', 'authenticated', 'tb@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000a103', 'authenticated', 'authenticated', 'tc@test.local', false, '00000000-0000-0000-0000-000000000000');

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
create or replace function pg_temp.a() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000a101') $$;
create or replace function pg_temp.b() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000a102') $$;
create or replace function pg_temp.c() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000a103') $$;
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

-- These checks count every guess as an attempt (top_ten_mistakes.test.sql covers
-- counting only mistakes, the default for this mode since 2026-12-12).
update game_modes set params = params || '{"top_ten_count_wrong_only": false}' where key = 'by_format';

-- --- Solo ------------------------------------------------------------------------
select pg_temp.new_room(2);
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
select pg_temp.ready_all(); select pg_temp.ready_all();
select is(pg_temp.phase(), 'rule', 'the fixed rule is explained before the first question');
select pg_temp.ready_all();
select pg_temp.a();
select throws_ok($q$select game_answer(pg_temp.room(), '{"text": "تفاح"}')$q$, '22023', 'not_open',
                 'reading time first: answering opens after it');
select pg_temp.root();
update room_rounds set opens_at = now() where room_id = pg_temp.room();  -- reading time over
select pg_temp.a();
select is(game_answer(pg_temp.room(), '{"text": "تفاح"}') ->> 'result', 'correct', 'A finds an answer');
select pg_temp.b();
select is((select l ->> 'text' from jsonb_array_elements(game_state(pg_temp.room()) -> 'locked') l
            where (l ->> 'position')::int = 1), 'تفاح', 'live reveal: B sees it at once');
select is(game_answer(pg_temp.room(), '{"text": "تفاح"}') ->> 'result', 'locked', 'it is A''s now');
select is((game_state(pg_temp.room()) -> 'me' ->> 'attempts')::int, 0, 'no attempt lost on a locked answer');
select pg_temp.root();
update game_modes set params = params || '{"top_ten_live_reveal": false}' where key = 'by_format';
select pg_temp.b();
select ok((select l ->> 'text' is null from jsonb_array_elements(game_state(pg_temp.room()) -> 'locked') l
            where (l ->> 'position')::int = 1), 'live reveal off: B only sees the slot is taken');
select pg_temp.root();
select pg_temp.expire();                     -- reveal
select pg_temp.ready_all();                  -- results
select pg_temp.ready_all();                  -- round 2 transition
select pg_temp.ready_all();
select is(pg_temp.phase(), 'question', 'from the second question on, no rule card');

-- --- Teams -----------------------------------------------------------------------------
select pg_temp.new_room(1);
select pg_temp.c(); select join_room((select v from t where k = 'code'), 'ج');
select pg_temp.root();
update rooms set teams_enabled = true where id = pg_temp.room();
update room_players set team = case when user_id = '00000000-0000-0000-0000-00000000a101' then 1 else 2 end
 where room_id = pg_temp.room();
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
select pg_temp.ready_all(); select pg_temp.ready_all(); select pg_temp.ready_all();
select is(pg_temp.phase(), 'question', 'the question opens for the first team');
update room_rounds set team_order = '{1,2}', turn = 1, opens_at = now() where room_id = pg_temp.room();

select pg_temp.b();
select throws_ok($q$select game_answer(pg_temp.room(), '{"text": "موز"}')$q$, '22023', 'not_your_turn',
                 'the other team waits for its turn');
select pg_temp.a();
select game_answer(pg_temp.room(), '{"text": "تفاح"}');
select game_answer(pg_temp.room(), '{"text": "سيارة"}');
select game_answer(pg_temp.room(), '{"text": "قلم"}');
select game_answer(pg_temp.room(), '{"text": "باب"}');
select game_answer(pg_temp.room(), '{"text": "نافذة"}');
select pg_temp.root();
select is((select turn from room_rounds where room_id = pg_temp.room()), 2,
          'two teams: five shared attempts, then the question passes on');

select pg_temp.c();
select is(game_answer(pg_temp.room(), '{"text": "تفاح"}') ->> 'result', 'locked', 'team 1''s answer is locked');
select is(game_answer(pg_temp.room(), '{"text": "موز"}') ->> 'result', 'correct', 'team 2 finds another');
select pg_temp.b();
select is(game_answer(pg_temp.room(), '{"text": "موز"}') ->> 'result', 'repeat', 'a teammate''s answer counts once');
select is((game_state(pg_temp.room()) -> 'turn' ->> 'attempts_left')::int, 4, 'and costs no attempt');

select * from finish();
rollback;
