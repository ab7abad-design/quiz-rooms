-- Owner's fixes 2026-12-12: no queue on the room lock, and with teams only
-- the team leaders' «جاهز» counts.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(12);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000f101', 'authenticated', 'authenticated', 'fa@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000f102', 'authenticated', 'authenticated', 'fb@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000f103', 'authenticated', 'authenticated', 'fc@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000f104', 'authenticated', 'authenticated', 'fd@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة تعليق"}', 995) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فئة تعليق"}', 10 from t where k = 'group' returning id)
insert into t select 'cat', id from x;

create or replace function pg_temp.add_q(name text, lvl int) returns uuid
language plpgsql as $$
declare q uuid;
begin
  insert into questions (category_id, format_key, level, prompt, status)
  values ((select v::uuid from t where k = 'cat'), 'mcq', lvl, name, 'approved') returning id into q;
  insert into question_answers (question_id, position, text, is_correct)
  select q, i, (array['أ', 'ب', 'ج', 'د'])[i], i = 1 from generate_series(1, 4) i;
  insert into question_modes (question_id, mode_id) select q, id from game_modes where key = 'board';
  return q;
end $$;
select pg_temp.add_q('f1', 1);
select pg_temp.add_q('f2', 2);
select pg_temp.add_q('f3', 3);

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;
create or replace function pg_temp.phase() returns text language sql as $$
  select phase from rooms where id = pg_temp.room() $$;
-- Filled in as postgres once the teams exist (players cannot call the helpers).
create or replace function pg_temp.member_of(tm int) returns text language sql as $$
  select v from t where k = 'member' || tm $$;
create or replace function pg_temp.leader_of(tm int) returns text language sql as $$
  select v from t where k = 'leader' || tm $$;

-- --- Locks and permissions --------------------------------------------------------------
select is((select has_function_privilege('authenticated', 'public.game_try_advance_nowait(uuid)', 'execute')),
          false, 'players cannot call the no-wait advance directly');
select is((select has_function_privilege('authenticated', 'public.game_ready_voter(uuid, uuid)', 'execute')),
          false, 'nor the ready-voter helper');
select matches((select prosrc from pg_proc where oid = 'public.game_require_player(uuid)'::regprocedure),
               'for update', 'every game write locks the room row first');
select matches((select prosrc from pg_proc where oid = 'public.game_advance(uuid)'::regprocedure),
               'game_try_advance_nowait', 'the phones'' nudge does not wait in a queue');
select matches((select prosrc from pg_proc where oid = 'public.rooms_tick()'::regprocedure),
               'game_try_advance_nowait', 'nor does the server tick');

-- --- Teams: only the leaders' ready counts -------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000f101');
insert into t values ('code', create_room('board', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'category_count', 1, 'max_players', 4)));
select pg_temp.root();
insert into t select 'room', id from rooms where code = (select v from t where k = 'code');
select pg_temp.as_('00000000-0000-0000-0000-00000000f101'); select join_room((select v from t where k = 'code'), 'أ');
select pg_temp.as_('00000000-0000-0000-0000-00000000f102'); select join_room((select v from t where k = 'code'), 'ب');
select pg_temp.as_('00000000-0000-0000-0000-00000000f103'); select join_room((select v from t where k = 'code'), 'ج');
select pg_temp.as_('00000000-0000-0000-0000-00000000f104'); select join_room((select v from t where k = 'code'), 'د');
select pg_temp.root();
update rooms set status = 'playing', started_at = now(), phase = 'intro', round = 0,
                 phase_started_at = now(), phase_deadline = now() + interval '1 hour'
 where id = pg_temp.room();
insert into t select 'leader' || tm, game_team_leader(pg_temp.room(), tm)::text from generate_series(1, 2) tm;
insert into t select 'member' || tm,
  (select user_id::text from room_players where room_id = pg_temp.room() and team = tm and status = 'active'
      and user_id <> game_team_leader(pg_temp.room(), tm) limit 1)
  from generate_series(1, 2) tm;

select is((select array_agg(game_ready_voter(pg_temp.room(), user_id) order by game_ready_voter(pg_temp.room(), user_id))
             from room_players where room_id = pg_temp.room()),
          array[false, false, true, true], 'two teams of two: two leaders vote');

select pg_temp.as_(pg_temp.leader_of(1));
select is((select count(*)::int from jsonb_array_elements(game_state(pg_temp.room()) -> 'players') p
            where (p ->> 'votes')::boolean), 2, 'the screen knows whose ready counts');

-- Both members ready: nothing moves.
select pg_temp.as_(pg_temp.member_of(1)); select game_ready(pg_temp.room());
select pg_temp.as_(pg_temp.member_of(2)); select game_ready(pg_temp.room());
select pg_temp.root();
select is(pg_temp.phase(), 'intro', 'members alone do not move the screen');

-- One leader: still waiting; both leaders: it moves.
select pg_temp.as_(pg_temp.leader_of(1)); select game_ready(pg_temp.room());
select pg_temp.root();
select is(pg_temp.phase(), 'intro', 'one leader is not enough');
select pg_temp.as_(pg_temp.leader_of(2)); select game_ready(pg_temp.room());
select pg_temp.root();
select isnt(pg_temp.phase(), 'intro', 'all team leaders ready: the screen moves on');

-- --- Solo: everyone still counts --------------------------------------------------------------
update rooms set status = 'playing', finished_at = null, teams_enabled = false, phase = 'intro', phase_deadline = now() + interval '1 hour'
 where id = pg_temp.room();
update room_players set phase_ready = null where room_id = pg_temp.room();
select is((select bool_and(game_ready_voter(pg_temp.room(), user_id)) from room_players where room_id = pg_temp.room()),
          true, 'solo: every player votes');
select pg_temp.as_('00000000-0000-0000-0000-00000000f101'); select game_ready(pg_temp.room());
select pg_temp.as_('00000000-0000-0000-0000-00000000f102'); select game_ready(pg_temp.room());
select pg_temp.as_('00000000-0000-0000-0000-00000000f103'); select game_ready(pg_temp.room());
select pg_temp.root();
select is(pg_temp.phase(), 'intro', 'solo: three of four is not enough');

select * from finish();
rollback;
