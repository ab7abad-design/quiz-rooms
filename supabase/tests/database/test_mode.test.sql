-- Test mode and tier-reserved categories.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(13);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-0000000000e1', 'authenticated', 'authenticated', 'tester@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000e2', 'authenticated', 'authenticated', null, true, '00000000-0000-0000-0000-000000000000');
insert into staff_roles (id, name) values ('00000000-0000-0000-0000-0000000000f1', '{"ar": "مختبر"}');
insert into role_permissions values ('00000000-0000-0000-0000-0000000000f1', 'game.test_mode');
insert into staff_members (user_id, role_id) values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000f1');
-- Capitals is gold-only for this test.
update question_categories set required_tier_id = (select id from tiers where key = 'gold') where name ->> 'ar' = 'عواصم';

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create temp table t (k text primary key, v text);
grant all on t to public;
create or replace function pg_temp.geo() returns jsonb language sql as $$
  select jsonb_build_array((select id from public.question_groups where name ->> 'ar' = 'جغرافيا'))
$$;
create or replace function pg_temp.cat(cat_name text) returns uuid language sql as $$
  select id from public.question_categories where name ->> 'ar' = cat_name
$$;

-- A normal guest
select pg_temp.as_('00000000-0000-0000-0000-0000000000e2');
select is((my_account() ->> 'test_mode')::boolean, false, 'players have no test mode');
select throws_ok($$select create_room('quick', jsonb_build_object('group_ids', pg_temp.geo(), 'rounds', 50))$$,
                 '22023', 'bad_rounds', 'players keep their tier limits');
insert into t values ('g', join_room(create_room('quick', jsonb_build_object('group_ids', pg_temp.geo())), 'زائر'));
select throws_ok($$select pick_categories((select v::uuid from t where k = 'g'), array[pg_temp.cat('عواصم')])$$,
                 '22023', 'tier_required', 'a gold-only category is refused for a guest');
select lives_ok($$select pick_categories((select v::uuid from t where k = 'g'), array[pg_temp.cat('أعلام')])$$,
                'other categories are fine');
select throws_ok($$select force_start((select v::uuid from t where k = 'g'))$$, '42501', null, 'players cannot force a start');
select throws_ok($$select start_now((select v::uuid from t where k = 'g'))$$, '22023', 'need_players',
                 'a player alone cannot start early');

-- The tester
select pg_temp.as_('00000000-0000-0000-0000-0000000000e1');
select is((my_account() ->> 'test_mode')::boolean, true, 'tester has test mode');
insert into t values ('code', create_room('quick', jsonb_build_object('group_ids', pg_temp.geo(), 'rounds', 50)));
select ok((select v from t where k = 'code') is not null, 'tester goes beyond tier limits');
insert into t values ('r', join_room((select v from t where k = 'code'), 'مختبر'));
select lives_ok($$select pick_categories((select v::uuid from t where k = 'r'), array[pg_temp.cat('عواصم')])$$,
                'tester may pick a gold-only category');
select lives_ok($$select force_start((select v::uuid from t where k = 'r'))$$, 'tester starts alone at once');
select is((room_state((select v::uuid from t where k = 'r')) -> 'room' ->> 'status'), 'playing', 'the room is playing');
insert into t values ('r2', join_room(create_room('quick', jsonb_build_object('group_ids', pg_temp.geo())), 'مختبر'));
select lives_ok($$select start_now((select v::uuid from t where k = 'r2'))$$,
                'the tester''s «ابدأ الآن» starts alone too (the app shows it instead of the test button)');
select is((room_state((select v::uuid from t where k = 'r2')) -> 'room' ->> 'status'), 'playing', 'that room is playing');

select * from finish();
rollback;
