-- Category board: the board, turns, one transfer, cell points, random pick
-- on timeout, and the end when no cell is left.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(19);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000b101', 'authenticated', 'authenticated', 'ba@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000b102', 'authenticated', 'authenticated', 'bb@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة لوحة"}', 997) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فئة 1"}', 10 from t where k = 'group' returning id)
insert into t select 'cat1', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فئة 2"}', 20 from t where k = 'group' returning id)
insert into t select 'cat2', id from x;

create or replace function pg_temp.add_q(name text, cat text, fmt text, lvl int, answers text[], correct boolean[]) returns uuid
language plpgsql as $$
declare q uuid;
begin
  insert into questions (category_id, format_key, level, prompt, status)
  values ((select v::uuid from t where k = cat), fmt, lvl, name, 'approved') returning id into q;
  insert into question_answers (question_id, position, text, is_correct)
  select q, i, answers[i], correct[i] from generate_subscripts(answers, 1) i;
  insert into question_modes (question_id, mode_id) select q, id from game_modes where key = 'board';
  insert into t values (name, q);
  return q;
end $$;
select pg_temp.add_q('mcq', 'cat1', 'mcq', 1, array['المشتري', 'زحل', 'الأرض', 'المريخ'], array[true, false, false, false]);
select pg_temp.add_q('typed', 'cat1', 'typed', 3, array['باريس'], array[true]);
select pg_temp.add_q('lonely', 'cat2', 'typed', 1, array['جدة'], array[true]);
select pg_temp.add_q('order', 'cat1', 'order', 2, array['واحد', 'اثنان', 'ثلاثة', 'أربعة'], array[true, true, true, true]);

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;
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
  perform pg_temp.as_('00000000-0000-0000-0000-00000000b101'); perform game_advance(pg_temp.room());
  perform pg_temp.root();
end $$;
create or replace function pg_temp.phase() returns text language sql as $$ select phase from rooms where id = pg_temp.room() $$;
create or replace function pg_temp.side(n int) returns text language sql as $$
  select sides[n] from room_rounds where room_id = pg_temp.room() and round = (select round from rooms where id = pg_temp.room()) $$;
create or replace function pg_temp.answer_id(q text, txt text) returns text language sql security definer as $$
  select id::text from question_answers where question_id = (select v::uuid from t where k = q) and text = txt $$;
create or replace function pg_temp.order_ids() returns jsonb language sql security definer as $$
  select jsonb_agg(id order by case position when 3 then 4 when 4 then 3 else position end)
    from question_answers where question_id = (select v::uuid from t where k = 'order') $$;
create or replace function pg_temp.points(uid text, rnd int) returns int language sql as $$
  select points from room_answers where room_id = pg_temp.room() and round = rnd and user_id = uid::uuid $$;

-- These checks cover the transfer mechanics in a two-player solo room, so the
-- step-23 rule (pass only with exactly two teams; board starts in teams) is
-- switched off here. teams_board_pass.test.sql covers the rule itself.
update game_modes set params = params || '{"board_pass_two_teams_only": false, "teams_default": false}'::jsonb
 where key = 'board';

-- --- Room and board ------------------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000b101');
insert into t values ('code', create_room('board', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'category_count', 2)));
select pg_temp.root();
insert into t select 'room', id from rooms where code = (select v from t where k = 'code');
select pg_temp.as_('00000000-0000-0000-0000-00000000b101'); select join_room((select v from t where k = 'code'), 'أ');
select pg_temp.as_('00000000-0000-0000-0000-00000000b102'); select join_room((select v from t where k = 'code'), 'ب');
select pg_temp.root();
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();

select is((select count(*)::int from room_board where room_id = pg_temp.room()), 3,
          'only the complete category is on the board: 1 × 3 levels');
select is((select count(*)::int from room_board where room_id = pg_temp.room() and category_id = (select v::uuid from t where k = 'cat2')), 0,
          'a category missing a level never fills in');
select is((select total_rounds from rooms where id = pg_temp.room()), 3, 'one round per open cell');

select pg_temp.as_('00000000-0000-0000-0000-00000000b101');
select is(array(select board_categories(pg_temp.room())), array[(select v::uuid from t where k = 'cat1')],
          'players see only complete categories');
select pg_temp.root();
select pg_temp.ready_all();
select is(pg_temp.phase(), 'board', 'the first side picks a cell');
insert into t values ('first', pg_temp.side(1)), ('second', pg_temp.side(2));

-- --- Turn 1: wrong answer, the question passes once -------------------------------
select pg_temp.as_((select v from t where k = 'second'));
select throws_ok($q$select game_board_pick(pg_temp.room(), (select v::uuid from t where k = 'cat1'), 1)$q$,
                 '22023', 'not_your_turn', 'only the side on turn picks');
select pg_temp.as_((select v from t where k = 'first'));
select throws_ok($q$select game_board_pick(pg_temp.room(), (select v::uuid from t where k = 'cat2'), 1)$q$,
                 '22023', 'cell_taken', 'a cell not on the board cannot be picked');
select game_board_pick(pg_temp.room(), (select v::uuid from t where k = 'cat1'), 1);
select pg_temp.root();
select is((select array[format_key, board_points::text] from room_rounds where room_id = pg_temp.room() and round = 1),
          array['mcq', '300'], 'the cell''s question at its level, worth the row''s points');
select pg_temp.ready_all();
select pg_temp.as_((select v from t where k = 'second'));
select throws_ok($q$select game_answer(pg_temp.room(), jsonb_build_object('choice', pg_temp.answer_id('mcq', 'المشتري')))$q$,
                 '22023', 'not_your_turn', 'the other side waits');
select pg_temp.as_((select v from t where k = 'first'));
select game_answer(pg_temp.room(), jsonb_build_object('choice', pg_temp.answer_id('mcq', 'زحل')));
select pg_temp.root();
select is((select turn from room_rounds where room_id = pg_temp.room() and round = 1), 2, 'wrong: the question passes on');
select pg_temp.as_((select v from t where k = 'second'));
select game_answer(pg_temp.room(), jsonb_build_object('choice', pg_temp.answer_id('mcq', 'المشتري')));
select pg_temp.root();
select is(array[pg_temp.points((select v from t where k = 'first'), 1), pg_temp.points((select v from t where k = 'second'), 1)],
          array[0, 300], 'the full value to who answered, no penalty');

-- --- Turn 2: the next side picks; order earns its share ----------------------------
select pg_temp.ready_all(); select pg_temp.ready_all();
select is(pg_temp.side(1), (select v from t where k = 'second'), 'the turn goes round');
select pg_temp.as_((select v from t where k = 'second'));
select game_board_pick(pg_temp.room(), (select v::uuid from t where k = 'cat1'), 2);
select pg_temp.ready_all();
select pg_temp.as_((select v from t where k = 'second'));
select game_answer(pg_temp.room(), jsonb_build_object('order', pg_temp.order_ids()));
select pg_temp.root();
select is(pg_temp.points((select v from t where k = 'second'), 2), 300, 'order: 2 of 4 in place = half of 600');

-- --- Turn 3: no pick in time, nobody answers -----------------------------------------
select pg_temp.ready_all(); select pg_temp.ready_all();
select pg_temp.expire();
select is((select format_key from room_rounds where room_id = pg_temp.room() and round = 3), 'typed',
          'no pick in time: a random open cell');
select pg_temp.ready_all();
select pg_temp.expire();
select is((select turn from room_rounds where room_id = pg_temp.room() and round = 3), 2, 'too late also passes on');
select pg_temp.expire();
select pg_temp.ready_all(); select pg_temp.ready_all();
select is((select status from rooms where id = pg_temp.room()), 'finished', 'no cell left: the match ends');
select is((select leader_ids from rooms where id = pg_temp.room()), array[(select v::uuid from t where k = 'second')],
          'the winner');

-- --- Teams: the leader picks and answers -----------------------------------------
insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000b103', 'authenticated', 'authenticated', 'bc@test.local', false, '00000000-0000-0000-0000-000000000000');
select pg_temp.as_('00000000-0000-0000-0000-00000000b101');
insert into t values ('code2', create_room('board', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'category_count', 2)));
select pg_temp.root();
update t set v = (select id::text from rooms where code = (select v from t where k = 'code2')) where k = 'room';
select pg_temp.as_('00000000-0000-0000-0000-00000000b101'); select join_room((select v from t where k = 'code2'), 'أ');
select pg_temp.as_('00000000-0000-0000-0000-00000000b102'); select join_room((select v from t where k = 'code2'), 'ب');
select pg_temp.as_('00000000-0000-0000-0000-00000000b103'); select join_room((select v from t where k = 'code2'), 'ج');
select pg_temp.root();
update rooms set teams_enabled = true where id = pg_temp.room();
update room_players set team = case when user_id = '00000000-0000-0000-0000-00000000b101' then 1 else 2 end,
       team_leader = (user_id = '00000000-0000-0000-0000-00000000b102')
 where room_id = pg_temp.room();
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
update rooms set board_order = '{2,1}' where id = pg_temp.room();
select pg_temp.ready_all();
select pg_temp.as_('00000000-0000-0000-0000-00000000b103');
select throws_ok($q$select game_board_pick(pg_temp.room(), (select v::uuid from t where k = 'cat1'), 1)$q$,
                 '22023', 'leader_picks', 'in a team the leader picks');
select pg_temp.as_('00000000-0000-0000-0000-00000000b102');
select game_board_pick(pg_temp.room(), (select v::uuid from t where k = 'cat1'), 1);
select pg_temp.root();
select pg_temp.ready_all();
select pg_temp.as_('00000000-0000-0000-0000-00000000b103');
select throws_ok($q$select game_answer(pg_temp.room(), '{"text": "x"}')$q$, '22023', 'leader_answers',
                 'and the leader answers');
select pg_temp.root();

select * from finish();
rollback;
