-- Question bank search and bulk actions keep the single-edit rules.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(9);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000c701', 'authenticated', 'authenticated', 'rev@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000c702', 'authenticated', 'authenticated', 'wri@test.local', false, '00000000-0000-0000-0000-000000000000');
insert into staff_roles (id, name) values
  ('00000000-0000-0000-0000-00000000c7f1', '{"ar": "مراجع"}'),
  ('00000000-0000-0000-0000-00000000c7f2', '{"ar": "كاتب"}');
insert into role_permissions values
  ('00000000-0000-0000-0000-00000000c7f1', 'questions.review'),
  ('00000000-0000-0000-0000-00000000c7f2', 'questions.write');
insert into staff_members (user_id, role_id) values
  ('00000000-0000-0000-0000-00000000c701', '00000000-0000-0000-0000-00000000c7f1'),
  ('00000000-0000-0000-0000-00000000c702', '00000000-0000-0000-0000-00000000c7f2');

create temp table t (k text primary key, v text);
grant all on t to public;
with g as (insert into question_groups (name, sort) values ('{"ar": "مجموعة جماعي"}', 996) returning id),
     c as (insert into question_categories (group_id, name, sort) select id, '{"ar": "فئة جماعي"}', 10 from g returning id)
insert into t select 'cat', id from c;
insert into questions (id, category_id, format_key, level, prompt, status)
select v::uuid, (select v::uuid from t where k = 'cat'), f, 1, p, 'pending'
  from (values ('00000000-0000-0000-0000-00000000c711', 'mcq', 'سؤال جماعي أ'),
               ('00000000-0000-0000-0000-00000000c712', 'typed', 'سؤال جماعي ب'),
               ('00000000-0000-0000-0000-00000000c713', 'bluff', 'سؤال جماعي ج')) as x(v, f, p);
insert into question_modes (question_id, mode_id)
select q, (select id from game_modes where key = 'quick')
  from unnest(array['00000000-0000-0000-0000-00000000c711', '00000000-0000-0000-0000-00000000c712',
                    '00000000-0000-0000-0000-00000000c713']::uuid[]) q;

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.ids() returns uuid[] language sql as $$
  select array['00000000-0000-0000-0000-00000000c711', '00000000-0000-0000-0000-00000000c712',
               '00000000-0000-0000-0000-00000000c713']::uuid[] $$;

select pg_temp.as_('00000000-0000-0000-0000-00000000c702');
select is((admin_question_search(jsonb_build_object('category_id', (select v from t where k = 'cat')), 50, 0) ->> 'total')::int, 3,
          'search counts the matches');
select throws_ok($q$select admin_questions_bulk(pg_temp.ids(), 'approve')$q$, '42501', null,
                 'a writer cannot approve, in bulk either');

select pg_temp.as_('00000000-0000-0000-0000-00000000c701');
select is(admin_questions_bulk(pg_temp.ids(), 'set_level', '2'), 3, 'a reviewer sets the level of three');
select is(admin_questions_bulk(pg_temp.ids(), 'add_mode', (select id::text from game_modes where key = 'board')), 2,
          'the board mode is added only where it allows the format (not bluff)');
select is((admin_question_search(jsonb_build_object('mode_id', (select id from game_modes where key = 'board'), 'level', 2,
                                             'category_id', (select v from t where k = 'cat')), 50, 0)
           ->> 'total')::int, 2, 'filter by mode and level');
select is(admin_questions_bulk(pg_temp.ids(), 'remove_mode', (select id::text from game_modes where key = 'quick')), 2,
          'a mode is removed, but never a question''s last one');
select is(admin_questions_bulk(pg_temp.ids(), 'approve'), 3, 'approve all three');
select is((admin_question_search(jsonb_build_object('status', 'approved', 'search', 'جماعي'), 50, 0) ->> 'total')::int, 3,
          'they are approved');
select throws_ok($q$select admin_questions_bulk(pg_temp.ids(), 'set_level', '0')$q$, '22023', 'bad_level',
                 'level must be 1 or more');

select * from finish();
rollback;
