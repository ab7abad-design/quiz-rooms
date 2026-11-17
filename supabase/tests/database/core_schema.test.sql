-- Core schema tests. Run: supabase test db --remote
-- Everything happens inside one transaction and is rolled back.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(37);

-- ---------------------------------------------------------------------------
-- Test users: owner, question writer, question reviewer, registered player, guest
-- ---------------------------------------------------------------------------
insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated', 'owner@test.local',    false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated', 'writer@test.local',   false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000a3', 'authenticated', 'authenticated', 'reviewer@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000a4', 'authenticated', 'authenticated', 'player@test.local',   false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000a5', 'authenticated', 'authenticated', null,                  true,  '00000000-0000-0000-0000-000000000000');

insert into public.app_owners (user_id) values ('00000000-0000-0000-0000-0000000000a1');

insert into public.staff_roles (id, name) values
  ('00000000-0000-0000-0000-0000000000b1', '{"ar": "كاتب أسئلة"}'),
  ('00000000-0000-0000-0000-0000000000b2', '{"ar": "مراجع أسئلة"}');
insert into public.role_permissions (role_id, permission_key) values
  ('00000000-0000-0000-0000-0000000000b1', 'questions.write'),
  ('00000000-0000-0000-0000-0000000000b2', 'questions.review'),
  ('00000000-0000-0000-0000-0000000000b2', 'questions.write');
insert into public.staff_members (user_id, role_id) values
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

-- ---------------------------------------------------------------------------
-- Seed data
-- ---------------------------------------------------------------------------
select is((select count(*)::int from question_categories), 46, '46 seeded categories');
select is((select count(*)::int from question_groups), 8, '8 seeded groups');
select is((select count(*)::int from game_modes), 3, '3 seeded modes');
select is((select count(*)::int from lifelines), 7, '7 seeded lifelines');
select is((select allowed from rule_compatibility where format_key = 'bluff' and component_key = 'first_correct'),
          false, 'bluff is not compatible with first correct answer');

-- ---------------------------------------------------------------------------
-- Arabic normalisation
-- ---------------------------------------------------------------------------
select is(normalize_ar('الهِلال'), 'هلال', 'removes diacritics and the definite article');
select is(normalize_ar('نادي الهلال'), 'نادي هلال', 'removes the article inside a phrase');
select is(normalize_ar('أحمد'), normalize_ar('احمد'), 'unifies alef forms');
select is(normalize_ar('مدرسة'), normalize_ar('مدرسه'), 'unifies taa marbuta');
select is(normalize_ar('مصطفى'), normalize_ar('مصطفي'), 'unifies alef maqsura');
select is(normalize_ar('  Real   Madrid '), 'real madrid', 'lower-cases and trims Latin');
select is(normalize_ar('٢٠٢٢'), '2022', 'converts Arabic-Indic digits');

-- ---------------------------------------------------------------------------
-- New users get profile rows; tier defaults
-- ---------------------------------------------------------------------------
select ok(exists (select 1 from profiles where id = '00000000-0000-0000-0000-0000000000a5'), 'guest gets a profile');
select ok(exists (select 1 from player_stats where user_id = '00000000-0000-0000-0000-0000000000a5'), 'guest gets stats row');

select pg_temp.login('00000000-0000-0000-0000-0000000000a5');
select is(my_tier() -> 'tier' ->> 'key', 'guest', 'anonymous user is a guest');
select is(my_tier() -> 'limits' -> 'public_chat_write', 'false'::jsonb, 'guest cannot write in public chat');
select throws_ok(
  $$update profiles set custom_avatar_path = 'x.png' where id = '00000000-0000-0000-0000-0000000000a5'$$,
  '42501', null, 'guest cannot set a custom photo');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000000a4');
select is(my_tier() -> 'tier' ->> 'key', 'normal', 'registered user is normal');
select is(my_tier() -> 'limits' -> 'max_teams', '2'::jsonb, 'normal max teams = 2');
select throws_ok(
  $$select grant_tier('00000000-0000-0000-0000-0000000000a4', 'gold', 30)$$,
  '42501', null, 'player cannot grant tiers');
select pg_temp.logout();

-- Owner grants gold for 30 days.
select pg_temp.login('00000000-0000-0000-0000-0000000000a1');
select lives_ok($$select grant_tier('00000000-0000-0000-0000-0000000000a4', 'gold', 30)$$, 'owner grants gold');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000000a4');
select is(my_tier() -> 'tier' ->> 'key', 'gold', 'granted player is gold');
select is(my_tier() -> 'limits' -> 'max_teams', '6'::jsonb, 'gold max teams = 6');
select pg_temp.logout();

-- An expired grant does not count.
update tier_grants set starts_at = now() - interval '40 days', ends_at = now() - interval '10 days'
 where user_id = '00000000-0000-0000-0000-0000000000a4';
select pg_temp.login('00000000-0000-0000-0000-0000000000a4');
select is(my_tier() -> 'tier' ->> 'key', 'normal', 'expired grant falls back to normal');

-- ---------------------------------------------------------------------------
-- Players cannot read questions/answers or change settings
-- ---------------------------------------------------------------------------
select ok((select count(*) from question_categories) = 46, 'player reads categories');
select is((select count(*)::int from questions), 0, 'player reads no questions');
select is((select count(*)::int from question_answers), 0, 'player reads no answers');
update app_settings set value = '1' where key = 'room.kick_vote_pct';
select pg_temp.logout();
select is((select value from app_settings where key = 'room.kick_vote_pct'), '75'::jsonb, 'player cannot change settings');

-- ---------------------------------------------------------------------------
-- Question workflow
-- ---------------------------------------------------------------------------
select pg_temp.login('00000000-0000-0000-0000-0000000000a2');
insert into questions (id, category_id, format_key, prompt, status)
select '00000000-0000-0000-0000-0000000000c1', id, 'typed', 'ما عاصمة السعودية؟', 'approved'
  from question_categories where name ->> 'ar' = 'عواصم';
select is((select status from questions where id = '00000000-0000-0000-0000-0000000000c1'), 'pending',
          'writer''s question is forced to pending');
select throws_ok(
  $$update questions set status = 'approved' where id = '00000000-0000-0000-0000-0000000000c1'$$,
  '42501', null, 'writer cannot approve');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000000a3');
update questions set status = 'approved' where id = '00000000-0000-0000-0000-0000000000c1';
select is((select status from questions where id = '00000000-0000-0000-0000-0000000000c1'), 'approved',
          'reviewer approves');
select is((select reviewed_by from questions where id = '00000000-0000-0000-0000-0000000000c1'),
          '00000000-0000-0000-0000-0000000000a3'::uuid, 'reviewer is recorded');
select pg_temp.logout();
-- Checked as the database owner: the reviewer has no audit.view permission.
select ok(exists (select 1 from audit_log where table_name = 'questions'
                    and actor_id = '00000000-0000-0000-0000-0000000000a3' and action = 'UPDATE'),
          'moderator action is in the audit log');

update questions set times_used = 1 where id = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.login('00000000-0000-0000-0000-0000000000a3');
select throws_ok(
  $$delete from questions where id = '00000000-0000-0000-0000-0000000000c1'$$,
  '23503', null, 'a played question cannot be deleted');
select is((select count(*)::int from audit_log), 0, 'moderator without audit.view sees no log');
select pg_temp.logout();

-- ---------------------------------------------------------------------------
-- Owner reverts a change
-- ---------------------------------------------------------------------------
select pg_temp.login('00000000-0000-0000-0000-0000000000a1');
update app_settings set value = '60' where key = 'room.kick_vote_pct';
select revert_audit((select max(id) from audit_log where table_name = 'app_settings'));
select is((select value from app_settings where key = 'room.kick_vote_pct'), '75'::jsonb, 'owner revert restores the old value');
select ok(exists (select 1 from audit_log where action = 'REVERT'), 'revert is logged');
select pg_temp.logout();

select * from finish();
rollback;
