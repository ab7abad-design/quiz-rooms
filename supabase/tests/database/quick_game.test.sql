-- Quick question: one full match between two players.
-- Rounds are pinned to known questions and rules after each draw so the
-- points are predictable. now() is fixed inside a transaction, so phases end
-- by everyone being done, or by moving a deadline into the past.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(40);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000e001', 'authenticated', 'authenticated', 'ga@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000e002', 'authenticated', 'authenticated', 'gb@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;

-- A group, a category and one approved question per format.
with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة اختبار"}', 999) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فئة اختبار"}', 10 from t where k = 'group' returning id)
insert into t select 'cat', id from x;

create or replace function pg_temp.add_q(fmt text, prompt text, answers text[], correct boolean[]) returns uuid
language plpgsql as $$
declare q uuid;
begin
  insert into questions (category_id, format_key, prompt, status)
  values ((select v::uuid from t where k = 'cat'), fmt, prompt, 'approved') returning id into q;
  insert into question_answers (question_id, position, text, is_correct)
  select q, i, answers[i], correct[i] from generate_subscripts(answers, 1) i;
  insert into question_modes (question_id, mode_id) select q, id from game_modes where key = 'quick';
  insert into t values (fmt, q);
  return q;
end $$;
select pg_temp.add_q('mcq', 'أكبر كوكب؟', array['المشتري', 'زحل', 'الأرض', 'المريخ'], array[true, false, false, false]);
select pg_temp.add_q('typed', 'عاصمة فرنسا؟', array['باريس'], array[true]);
select pg_temp.add_q('top_ten', 'أشهر الفواكه', array['تفاح', 'موز', 'برتقال', 'عنب', 'مانجو', 'فراولة', 'بطيخ', 'رمان', 'تين', 'كيوي'],
                     array[true, true, true, true, true, true, true, true, true, true]);
select pg_temp.add_q('bluff', 'عاصمة السعودية؟', array['الرياض'], array[true]);
select pg_temp.add_q('order', 'رتّب من الأصغر', array['واحد', 'اثنان', 'ثلاثة', 'أربعة'], array[true, true, true, true]);

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.order_ids(descending boolean) returns jsonb language sql security definer as $$
  select jsonb_agg(id order by case when descending then -position else position end) from question_answers
   where question_id = (select v::uuid from t where k = 'order') $$;
create or replace function pg_temp.room() returns uuid language sql as $$ select v::uuid from t where k = 'room' $$;
create or replace function pg_temp.a() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000e001') $$;
create or replace function pg_temp.b() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000e002') $$;
create or replace function pg_temp.ready_both() returns void language plpgsql as $$
begin
  perform pg_temp.a(); perform game_ready(pg_temp.room());
  perform pg_temp.b(); perform game_ready(pg_temp.room());
  perform pg_temp.root();
end $$;
-- Pins the current round to a question and rule (as root).
create or replace function pg_temp.pin(fmt text, scoring text, adds text[]) returns void language plpgsql as $$
declare q uuid := (select v::uuid from t where k = fmt);
begin
  update room_rounds set question_id = q, format_key = fmt, scoring_key = scoring, addons = adds,
         options = game_shuffled_options(q, fmt)
   where room_id = pg_temp.room() and round = (select round from rooms where id = pg_temp.room());
end $$;
create or replace function pg_temp.expire() returns void language plpgsql as $$
begin
  update rooms set phase_deadline = now() - interval '1 second' where id = pg_temp.room();
  perform pg_temp.a(); perform game_advance(pg_temp.room());
  perform pg_temp.root();
end $$;
create or replace function pg_temp.phase() returns text language sql as $$ select phase from rooms where id = pg_temp.room() $$;
create or replace function pg_temp.points(uid text) returns int language sql as $$
  select points from room_answers where room_id = pg_temp.room() and user_id = uid::uuid
     and round = (select round from rooms where id = pg_temp.room()) $$;
create or replace function pg_temp.answer_id(fmt text, txt text) returns text language sql security definer as $$
  select id::text from question_answers where question_id = (select v::uuid from t where k = fmt) and text = txt $$;

-- --- Room and start ----------------------------------------------------------
select pg_temp.a();
insert into t values ('code', create_room('quick', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'rounds', 5, 'lifelines', true)));
select pg_temp.root();
insert into t select 'room', id from rooms where code = (select v from t where k = 'code');
select pg_temp.a(); select join_room((select v from t where k = 'code'), 'لاعب أ');
select pg_temp.b(); select join_room((select v from t where k = 'code'), 'لاعب ب');
select pg_temp.root();
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();

select is(pg_temp.phase(), 'intro', 'the match starts with the explanation screen');
select is((select count(*)::int from room_rounds where room_id = pg_temp.room()), 5, 'five rounds are planned');

-- --- Round 1: choices, plain scoring -----------------------------------------
select pg_temp.ready_both();
select is(pg_temp.phase(), 'transition', 'everyone ready: the first round begins');
select pg_temp.pin('mcq', 'correct', '{}');
select pg_temp.ready_both();
select is(pg_temp.phase(), 'rule', 'then the rule card');
select pg_temp.ready_both();
select is(pg_temp.phase(), 'question', 'then the question');

select pg_temp.b();
select ok(not (game_state(pg_temp.room()) ? 'reveal'), 'no answers are shown during the question');
select is((select count(*)::int from jsonb_array_elements(game_state(pg_temp.room()) -> 'question' -> 'options') o where o ? 'correct'),
          0, 'choices do not say which one is correct');
select is((select count(*)::int from room_answers), 0, 'players cannot read the answers table');
select pg_temp.a();
select is(game_answer(pg_temp.room(), jsonb_build_object('choice', pg_temp.answer_id('mcq', 'المشتري'))) ->> 'result',
          'correct', 'a right choice');
select throws_ok($$select game_answer(pg_temp.room(), jsonb_build_object('choice', pg_temp.answer_id('mcq', 'زحل')))$$,
                 '22023', 'already_answered', 'one answer per question');
select pg_temp.b();
select is(game_answer(pg_temp.room(), jsonb_build_object('choice', pg_temp.answer_id('mcq', 'زحل'))) ->> 'result',
          'wrong', 'a wrong choice');
select pg_temp.root();
select is(pg_temp.phase(), 'reveal', 'everyone answered: the answers are revealed at once');
select is(array[pg_temp.points('00000000-0000-0000-0000-00000000e001'), pg_temp.points('00000000-0000-0000-0000-00000000e002')],
          array[10, 0], 'round 1 points');
select pg_temp.b();
select ok(game_state(pg_temp.room()) ? 'reveal', 'answers are shown after the question');
select pg_temp.root();

-- --- Round 2: typing with a typo, speed scoring ------------------------------
select pg_temp.ready_both();  -- results
select pg_temp.ready_both();  -- round 2
select pg_temp.pin('typed', 'speed', '{}');
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.a();
select is(game_answer(pg_temp.room(), '{"text": "بارس"}') ->> 'result', 'correct', 'a small typo is accepted');
select pg_temp.root();
update room_answers set answered_at = now() - interval '2 seconds'
 where room_id = pg_temp.room() and user_id = '00000000-0000-0000-0000-00000000e001' and round = 2;
select pg_temp.b(); select game_answer(pg_temp.room(), '{"text": "باريس"}');
select pg_temp.root();
select is(array[pg_temp.points('00000000-0000-0000-0000-00000000e001'), pg_temp.points('00000000-0000-0000-0000-00000000e002')],
          array[10, 8], 'speed: first correct 10, second 8');

-- --- Round 3: top ten, first-correct locks, lifelines -------------------------
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.pin('top_ten', 'correct', '{first_correct}');
select pg_temp.ready_both();
select is(pg_temp.phase(), 'rule', 'rule card: lifelines can be chosen');
select pg_temp.a();
select ok((select count(*) from jsonb_array_elements(game_state(pg_temp.room()) -> 'lifelines') l where l ->> 'key' = 'double') = 1,
          'the double lifeline is offered');
select is(game_use_lifeline(pg_temp.room(), 'double') ->> 'result', 'used', 'player A doubles');
select throws_ok($$select game_use_lifeline(pg_temp.room(), 'extra_time')$$, '22023', 'lifeline_used', 'one lifeline per question');
select pg_temp.b(); select game_use_lifeline(pg_temp.room(), 'hint');
select pg_temp.root();
select pg_temp.ready_both();
select pg_temp.a();
select is(game_answer(pg_temp.room(), '{"text": "كيوي"}') ->> 'result', 'correct', 'A finds the rarest answer');
select pg_temp.b();
select is(game_answer(pg_temp.room(), '{"text": "كيوي"}') ->> 'result', 'locked', 'taken answers are locked for others');
select is(game_answer(pg_temp.room(), '{"text": "تين"}') ->> 'result', 'correct', 'B finds the next one');
select is((game_state(pg_temp.room()) -> 'me' ->> 'attempts')::int, 1, 'a locked answer costs no attempt');
select pg_temp.root();
select is(pg_temp.phase(), 'reveal', 'quick mode: one top-ten attempt each, so the question ends');
select is((game_format_params((select id from game_modes where key = 'by_format'), 'top_ten') ->> 'attempts')::int, 3,
          'the top ten mode keeps three attempts');
select is(array[pg_temp.points('00000000-0000-0000-0000-00000000e001'), pg_temp.points('00000000-0000-0000-0000-00000000e002')],
          array[20, 9], 'top ten points; A doubled');

-- --- Round 4: bluff --------------------------------------------------------------
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.pin('bluff', 'correct', '{}');
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.a(); select game_answer(pg_temp.room(), '{"text": "جدة"}');
select pg_temp.b();
select is(game_answer(pg_temp.room(), '{"text": "الرياض"}') ->> 'result', 'write_fake', 'writing the real answer: now write a fake');
select game_answer(pg_temp.room(), '{"text": "كذبة"}');
select pg_temp.root();
select is(pg_temp.phase(), 'bluff_pick', 'all wrote: the pick stage opens');
select pg_temp.b();
select throws_ok($$select game_answer(pg_temp.room(), '{"pick": "c"}')$$, '22023', 'cannot_pick',
                 'who wrote the real answer does not pick');
select pg_temp.a();
select ok(not exists (select 1 from jsonb_array_elements(game_state(pg_temp.room()) -> 'pick_options') o
                      where o ->> 'key' = 'c' or o ->> 'key' = left(md5(normalize_ar(o ->> 'text')), 10)),
          'bluff: no key gives the answer away');
select is((select count(*)::int from jsonb_array_elements(game_state(pg_temp.room()) -> 'pick_options') o
            where (o ->> 'mine')::boolean), 1, 'bluff: my own fake is listed, flagged');
select throws_ok($$select game_answer(pg_temp.room(), '{"pick": "c"}')$$, '22023', 'bad_answer',
                 'bluff: the stored key of the answer is refused');
select throws_ok($$select game_answer(pg_temp.room(), jsonb_build_object('pick', (select o ->> 'key' from jsonb_array_elements(game_state(pg_temp.room()) -> 'pick_options') o where o ->> 'text' = 'جدة')))$$, '22023', 'own_fake',
                 'bluff: my own fake cannot be picked');
select game_answer(pg_temp.room(), jsonb_build_object('pick', (select o ->> 'key' from jsonb_array_elements(game_state(pg_temp.room()) -> 'pick_options') o where o ->> 'text' = 'كذبة')));
select pg_temp.root();
select is(array[pg_temp.points('00000000-0000-0000-0000-00000000e001'), pg_temp.points('00000000-0000-0000-0000-00000000e002')],
          array[0, 8], 'bluff: B gets 5 for the real answer and 3 for fooling A');

-- --- Round 5: order, then the end -------------------------------------------------
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.pin('order', 'correct', '{}');
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.a();
select game_answer(pg_temp.room(), jsonb_build_object('order', pg_temp.order_ids(false)));
select pg_temp.b();
select game_answer(pg_temp.room(), jsonb_build_object('order', pg_temp.order_ids(true)));
select pg_temp.root();
select is(pg_temp.points('00000000-0000-0000-0000-00000000e001'), 13, 'full order: 4 × 2 + 5');
select pg_temp.ready_both(); select pg_temp.ready_both();
select is((select array[status, phase] from rooms where id = pg_temp.room()), array['finished', 'finished'], 'the match is over');
select is((select leader_ids from rooms where id = pg_temp.room()), array['00000000-0000-0000-0000-00000000e001'::uuid],
          'A wins 53 to 25');
select is((select array[matches, wins] from player_stats where user_id = '00000000-0000-0000-0000-00000000e001'), array[1, 1],
          'the winner gets a match and a win');
select is((select array[times_answered, times_correct] from questions where id = (select v::uuid from t where k = 'mcq')),
          array[2, 1], 'question counters were updated by the players');

select * from finish();
rollback;
