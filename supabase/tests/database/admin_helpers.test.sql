-- Admin dashboard helpers. Run: bash supabase/tests/run-remote.sh
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(10);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated', 'owner@test.local',  false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated', 'mod@test.local',    false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000a4', 'authenticated', 'authenticated', 'player@test.local', false, '00000000-0000-0000-0000-000000000000');
insert into public.app_owners (user_id) values ('00000000-0000-0000-0000-0000000000a1');
-- The test owner must be the only owner (real owners return on rollback).
delete from public.app_owners where user_id <> '00000000-0000-0000-0000-0000000000a1';
insert into public.staff_roles (id, name) values ('00000000-0000-0000-0000-0000000000b1', '{"ar": "مشرف دردشة"}');
insert into public.role_permissions (role_id, permission_key) values ('00000000-0000-0000-0000-0000000000b1', 'chat.moderate');
insert into public.staff_members (user_id, role_id) values ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000b1');

create or replace function pg_temp.login(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.logout() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;

-- Owner finds users and reads their labels.
select pg_temp.login('00000000-0000-0000-0000-0000000000a1');
select is((select count(*)::int from admin_find_users('player@test')), 1, 'owner finds a user by email');
select is((select count(*)::int from admin_find_users('pl')), 0, 'short queries return nothing');
select is((select email from admin_user_info(array['00000000-0000-0000-0000-0000000000a2'::uuid])),
          'mod@test.local', 'owner reads user labels');
update app_settings set value = '70' where key = 'room.kick_vote_pct';
select is((select updated_by from app_settings where key = 'room.kick_vote_pct'),
          '00000000-0000-0000-0000-0000000000a1'::uuid, 'settings record who edited them');
select throws_ok($$delete from app_owners where user_id = '00000000-0000-0000-0000-0000000000a1'$$,
                 '23514', null, 'the last owner cannot be removed');
insert into staff_members (user_id, role_id) values ('00000000-0000-0000-0000-0000000000a4', '00000000-0000-0000-0000-0000000000b1');
select is((select assigned_by from staff_members where user_id = '00000000-0000-0000-0000-0000000000a4'),
          '00000000-0000-0000-0000-0000000000a1'::uuid, 'role assignment records who assigned it');
select pg_temp.logout();

-- A chat moderator and a player cannot look users up.
select pg_temp.login('00000000-0000-0000-0000-0000000000a2');
select throws_ok($$select * from admin_find_users('player@test')$$, '42501', null, 'chat moderator cannot search users');
select is((select array_agg(p order by p) from my_permissions() p), array['chat.moderate'], 'moderator sees only their permission');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000000a4');
select throws_ok($$select * from admin_user_info(array['00000000-0000-0000-0000-0000000000a1'::uuid])$$,
                 '42501', null, 'player cannot read user labels');
select is((select array_agg(p) from my_permissions() p), array['chat.moderate'], 'newly assigned role gives its permission');
select pg_temp.logout();

select * from finish();
rollback;
