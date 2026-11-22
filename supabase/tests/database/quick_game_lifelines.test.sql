-- Quick question: lifelines, teams and the cron backup.
-- Rounds are pinned to known questions and rules after each draw so the
-- points are predictable. now() is fixed inside a transaction, so phases end
-- by everyone being done, or by moving a deadline into the past.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(18);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000f001', 'authenticated', 'authenticated', 'la@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000f002', 'authenticated', 'authenticated', 'lb@test.local', false, '00000000-0000-0000-0000-000000000000');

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
  values ((select v::uuid from t where k = 'cat'), rtrim(fmt, '2'), prompt, 'approved') returning id into q;
  insert into question_answers (question_id, position, text, is_correct)
  select q, i, answers[i], correct[i] from generate_subscripts(answers, 1) i;
  insert into question_modes (question_id, mode_id) select q, id from game_modes where key = 'quick';
  insert into t values (fmt, q);
  return q;
end $$;
select pg_temp.add_q('mcq2', 'أصغر كوكب؟', array['عطارد', 'زحل', 'الأرض', 'المريخ'], array[true, false, false, false]);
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
create or replace function pg_temp.a() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000f001') $$;
create or replace function pg_temp.b() returns void language sql as $$ select pg_temp.as_('00000000-0000-0000-0000-00000000f002') $$;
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

-- --- Room with two teams --------------------------------------------------------
select pg_temp.a();
insert into t values ('code', create_room('quick', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')), 'rounds', 4, 'lifelines', true)));
select pg_temp.root();
insert into t select 'room', id from rooms where code = (select v from t where k = 'code');
-- These checks use more lifelines than the room default (3 per match, step 23);
-- no room limit here. round_extras.test.sql covers the limit.
update rooms set lifeline_uses = null where id = pg_temp.room();
select pg_temp.a(); select join_room((select v from t where k = 'code'), 'أ');
select pg_temp.b(); select join_room((select v from t where k = 'code'), 'ب');
select pg_temp.root();
update rooms set teams_enabled = true where id = pg_temp.room();
update room_players set team = case when user_id = '00000000-0000-0000-0000-00000000f001' then 1 else 2 end
 where room_id = pg_temp.room();
update rooms set status = 'playing', started_at = now() where id = pg_temp.room();
select pg_temp.ready_both();

-- --- Round 1: freeze and remove two ----------------------------------------------
select pg_temp.pin('mcq', 'speed', '{}');
select pg_temp.ready_both();
select pg_temp.a();
select throws_ok($q$select game_use_lifeline(pg_temp.room(), 'freeze', '00000000-0000-0000-0000-00000000f001')$q$,
                 '22023', 'bad_target', 'you cannot freeze yourself');
select is(game_use_lifeline(pg_temp.room(), 'freeze', '00000000-0000-0000-0000-00000000f002') ->> 'result', 'used',
          'A freezes B');
select pg_temp.b(); select game_use_lifeline(pg_temp.room(), 'remove_two');
select pg_temp.root();
select pg_temp.ready_both();
select pg_temp.b();
select is((select count(*)::int from jsonb_array_elements(game_state(pg_temp.room()) -> 'question' -> 'options') o where not coalesce((o ->> 'removed')::boolean, false)), 2, 'two wrong choices are gone for B');
select is((select count(*)::int from jsonb_array_elements(game_state(pg_temp.room()) -> 'question' -> 'options') o where (o ->> 'removed')::boolean), 2, 'the removed choices stay listed, flagged');
select throws_ok($q$select game_answer(pg_temp.room(), jsonb_build_object('choice', pg_temp.answer_id('mcq', 'المشتري')))$q$,
                 '22023', 'frozen', 'a frozen player waits');
select pg_temp.root();
select pg_temp.expire();
select is(pg_temp.phase(), 'reveal', 'time is up');

-- --- Round 2: extra time and a hint ------------------------------------------------
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.pin('typed', 'correct', '{}');
select pg_temp.ready_both();
select pg_temp.a(); select game_use_lifeline(pg_temp.room(), 'extra_time');
select pg_temp.b(); select game_use_lifeline(pg_temp.room(), 'hint');
select pg_temp.root();
select pg_temp.ready_both();
select ok((select phase_deadline >= now() + interval '30 seconds' from rooms where id = pg_temp.room()),
          'the question lasts until the extra time ends');
select pg_temp.b();
select is(game_state(pg_temp.room()) -> 'me' -> 'hint' ->> 'text', 'ب', 'hint: the first letter');
select pg_temp.root();
select pg_temp.expire();

-- --- Round 3: bluff with remove two ----------------------------------------------
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.pin('bluff', 'correct', '{}');
select pg_temp.ready_both();
select pg_temp.a(); select game_use_lifeline(pg_temp.room(), 'remove_two');
select pg_temp.b();
select throws_ok($q$select game_use_lifeline(pg_temp.room(), 'swap_question')$q$, '22023', 'lifeline_unavailable',
                 'no question swap in bluff');
select pg_temp.root();
select pg_temp.ready_both();
select pg_temp.a(); select game_answer(pg_temp.room(), '{"text": "جدة"}');
select pg_temp.b(); select game_answer(pg_temp.room(), '{"text": "الدمام"}');
select pg_temp.a();
select is((select count(*)::int from jsonb_array_elements(game_state(pg_temp.room()) -> 'pick_options') o
            where not (o ->> 'mine')::boolean and not (o ->> 'removed')::boolean), 1, 'A can pick only the real answer left');
select is((select count(*)::int from jsonb_array_elements(game_state(pg_temp.room()) -> 'pick_options') o
            where (o ->> 'removed')::boolean), 1, 'the removed fake stays listed, flagged');
select throws_ok($q$select game_answer(pg_temp.room(), jsonb_build_object('pick', (select o ->> 'key' from jsonb_array_elements(game_state(pg_temp.room()) -> 'pick_options') o where o ->> 'text' = 'الدمام')))$q$, '22023', 'bad_answer',
                 'a removed fake cannot be picked');
select game_answer(pg_temp.room(), jsonb_build_object('pick',
  (select o ->> 'key' from jsonb_array_elements(game_state(pg_temp.room()) -> 'pick_options') o
    where not (o ->> 'mine')::boolean and not (o ->> 'removed')::boolean)));
select pg_temp.root();
select pg_temp.expire();

-- --- Round 4: swap question; cron moves a quiet match on ---------------------------
select pg_temp.ready_both(); select pg_temp.ready_both();
select pg_temp.pin('mcq', 'correct', '{}');
select pg_temp.ready_both();
select pg_temp.a(); select game_use_lifeline(pg_temp.room(), 'swap_question');
select pg_temp.root();
select pg_temp.ready_both();
select pg_temp.a();
select is(game_state(pg_temp.room()) -> 'question' ->> 'prompt', 'أصغر كوكب؟', 'A got another question');
select is(game_answer(pg_temp.room(), jsonb_build_object('choice', pg_temp.answer_id('mcq2', 'عطارد'))) ->> 'result',
          'correct', 'and answers it');
select pg_temp.root();
update rooms set phase_deadline = now() - interval '1 second' where id = pg_temp.room();
select rooms_tick();
select is(pg_temp.phase(), 'reveal', 'the cron tick ends a phase nobody advanced');
select pg_temp.a();
select is((select o ->> 'text' from jsonb_array_elements(game_state(pg_temp.room()) -> 'reveal' -> 'answers') o
            where (o ->> 'correct')::boolean), 'عطارد', 'after a swap the reveal has the answer to A''s own question');
select pg_temp.b();
select is((select o ->> 'text' from jsonb_array_elements(game_state(pg_temp.room()) -> 'reveal' -> 'answers') o
            where (o ->> 'correct')::boolean), 'المشتري', 'the others keep the round''s answer');
select pg_temp.root();
select pg_temp.ready_both(); select pg_temp.ready_both();
select is((select leader_ids from rooms where id = pg_temp.room()), array['00000000-0000-0000-0000-00000000f001'::uuid],
          'team 1 wins: its members are the winners');

select * from finish();
rollback;
