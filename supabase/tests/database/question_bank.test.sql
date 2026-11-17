-- Question bank: saving, validation per format, permissions, counts.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(15);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated', 'writer@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000a3', 'authenticated', 'authenticated', 'reviewer@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000a4', 'authenticated', 'authenticated', 'player@test.local', false, '00000000-0000-0000-0000-000000000000');
insert into staff_roles (id, name) values
  ('00000000-0000-0000-0000-0000000000b1', '{"ar": "كاتب"}'),
  ('00000000-0000-0000-0000-0000000000b2', '{"ar": "مراجع"}');
insert into role_permissions values
  ('00000000-0000-0000-0000-0000000000b1', 'questions.write'),
  ('00000000-0000-0000-0000-0000000000b1', 'media.upload'),
  ('00000000-0000-0000-0000-0000000000b2', 'questions.review');
insert into staff_members (user_id, role_id) values
  ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000b1'),
  ('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-0000000000b2');

create or replace function pg_temp.login(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.logout() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;

-- Builds a save payload for the "عواصم" category in the given modes.
create or replace function pg_temp.q(fmt text, answers jsonb, modes text[] default array['quick'], qid text default null)
returns jsonb language sql as $$
  select jsonb_build_object(
    'id', qid,
    'category_id', (select id from public.question_categories where name ->> 'ar' = 'عواصم'),
    'format_key', fmt, 'level', 1, 'prompt', 'سؤال تجريبي',
    'mode_ids', (select jsonb_agg(id) from public.game_modes where key = any (modes)),
    'answers', answers)
$$;

-- Writer
select pg_temp.login('00000000-0000-0000-0000-0000000000a2');

select lives_ok(
  $$select admin_save_question(pg_temp.q('typed', '[{"text": "الرياض", "aliases": ["رياض", " "]}]'))$$,
  'writer saves a typed question');
select is((select status from questions where prompt = 'سؤال تجريبي' limit 1), 'pending', 'new question is pending');
select is((select aliases from question_answers a join questions q on q.id = a.question_id where q.prompt = 'سؤال تجريبي' limit 1),
          array['رياض'], 'blank aliases are dropped');
select is((select normalized from question_answers a join questions q on q.id = a.question_id where q.prompt = 'سؤال تجريبي' limit 1),
          'رياض', 'answer text is normalised for matching');

select throws_ok($$select admin_save_question(pg_temp.q('typed', '[]'))$$, '22023', 'answers_count', 'typed needs one answer');
select throws_ok($$select admin_save_question(pg_temp.q('top_ten', '[{"text": "a"}, {"text": "b"}]'))$$,
                 '22023', 'answers_count', 'top ten needs exactly 10 answers');
select throws_ok($$select admin_save_question(pg_temp.q('mcq',
                   '[{"text": "a", "is_correct": true}, {"text": "b", "is_correct": true}, {"text": "c", "is_correct": false}, {"text": "d", "is_correct": false}]'))$$,
                 '22023', 'one_correct', 'mcq needs exactly one correct option');
select throws_ok($$select admin_save_question(pg_temp.q('order', '[{"text": "a"}, {"text": "b"}, {"text": "c"}]'))$$,
                 '22023', 'answers_count', 'order needs 4 to 6 items');
select throws_ok($$select admin_save_question(pg_temp.q('typed', '[{"text": "  "}]'))$$,
                 '22023', 'empty_text', 'empty answers are rejected');
select throws_ok($$select admin_save_question(pg_temp.q('typed', '[{"text": "x"}]', array['top_ten']))$$,
                 '22023', 'mode_format', 'a mode only takes formats it allows');
select throws_ok($$select admin_save_question(pg_temp.q('typed', '[{"text": "x"}]', array[]::text[]))$$,
                 '22023', 'no_modes', 'a question needs at least one mode');

select lives_ok(
  $$select admin_save_question(pg_temp.q('order',
    '[{"text": "1"}, {"text": "2"}, {"text": "3"}, {"text": "4"}, {"text": "5"}]', array['quick', 'board']))$$,
  'order question with 5 items in two modes');
select pg_temp.logout();

-- Reviewer approves, then the writer can no longer edit it.
select pg_temp.login('00000000-0000-0000-0000-0000000000a3');
update questions set status = 'approved' where prompt = 'سؤال تجريبي' and format_key = 'typed';
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000000a2');
select throws_ok(
  format($$select admin_save_question(pg_temp.q('typed', '[{"text": "جدة"}]', array['quick'], %L))$$,
         (select id from questions where prompt = 'سؤال تجريبي' and format_key = 'typed')),
  '42501', null, 'writer cannot edit an approved question');
select is((select sum(n)::int from admin_bank_counts()), (select count(*)::int from questions),
          'counts cover every question');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000000a4');
select throws_ok($$select * from admin_bank_counts()$$, '42501', null, 'players cannot read bank counts');
select pg_temp.logout();

select * from finish();
rollback;
