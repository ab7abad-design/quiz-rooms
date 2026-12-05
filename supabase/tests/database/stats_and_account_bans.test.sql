-- Statistics page and account bans (owner request 2026-12-05).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(20);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-0000000000b1', 'authenticated', 'authenticated', 'boss@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000b2', 'authenticated', 'authenticated', 'mod@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000b3', 'authenticated', 'authenticated', 'banme@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000b4', 'authenticated', 'authenticated', null, true, '00000000-0000-0000-0000-000000000000');
insert into app_owners (user_id) values ('00000000-0000-0000-0000-0000000000b1');
insert into staff_roles (id, name) values ('00000000-0000-0000-0000-0000000000c1', '{"ar": "مشرف حسابات"}');
insert into role_permissions values
  ('00000000-0000-0000-0000-0000000000c1', 'accounts.manage'),
  ('00000000-0000-0000-0000-0000000000c1', 'stats.view');
insert into staff_members (user_id, role_id) values ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000c1');

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create temp table t (k text primary key, v text);
grant all on t to public;
create or replace function pg_temp.geo() returns jsonb language sql as $$
  select jsonb_build_array((select id from public.question_groups where name ->> 'ar' = 'جغرافيا'))
$$;

-- A guest opens a room the banned player will try to join.
select pg_temp.as_('00000000-0000-0000-0000-0000000000b4');
insert into t values ('code', create_room('quick', jsonb_build_object('group_ids', pg_temp.geo())));

-- A plain player sees none of it.
select pg_temp.as_('00000000-0000-0000-0000-0000000000b3');
select throws_ok($$select admin_stats(7)$$, '42501', null, 'players cannot read the statistics');
select throws_ok($$select admin_accounts()$$, '42501', null, 'players cannot list accounts');
select throws_ok($$select admin_ban_account('00000000-0000-0000-0000-0000000000b4')$$, '42501', null, 'players cannot ban');
select is(my_ban(), null, 'no ban yet');

-- The moderator
select pg_temp.as_('00000000-0000-0000-0000-0000000000b2');
select ok((admin_stats(null) -> 'accounts' ->> 'registered')::int >= 3, 'registered accounts are counted');
select ok((admin_stats(7) -> 'accounts' ->> 'new_guests')::int >= 1, 'new guests are counted');
select ok((select (x ->> 'total')::int >= 1 from jsonb_array_elements(admin_stats(1) -> 'rooms') x where x ->> 'key' = 'quick'),
          'rooms are counted per mode');
select is(jsonb_array_length(admin_stats(7) -> 'daily'), 7, 'one daily row per day of the period');
select is((admin_accounts('banme@') ->> 'total')::int, 1, 'search by email');
select throws_ok($$select admin_ban_account('00000000-0000-0000-0000-0000000000b1')$$, '22023', 'cannot_ban_owner', 'the owner cannot be banned');
select throws_ok($$select admin_ban_account('00000000-0000-0000-0000-0000000000b2')$$, '22023', 'cannot_ban_self', 'nor oneself');
select lives_ok($$select admin_ban_account('00000000-0000-0000-0000-0000000000b3', 60, 'سب وشتم')$$, 'a moderator bans a player');
select set_config('role', 'postgres', true);
select is((select count(*)::int from audit_log where table_name = 'account_bans'
            and actor_id = '00000000-0000-0000-0000-0000000000b2'), 1, 'the ban is in the audit log');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b2');
select ok((admin_accounts(null, 'banned') -> 'items') @> '[{"id": "00000000-0000-0000-0000-0000000000b3"}]',
          'the banned filter finds the player');

-- The banned player
select pg_temp.as_('00000000-0000-0000-0000-0000000000b3');
select is(my_ban() ->> 'reason', 'سب وشتم', 'the player sees the reason');
select throws_ok($$select create_room('quick', jsonb_build_object('group_ids', pg_temp.geo()))$$,
                 '22023', 'account_banned', 'a banned player cannot create a room');
select throws_ok($$select join_room((select v from t where k = 'code'), 'محظور')$$,
                 '22023', 'account_banned', 'nor join one');
select throws_ok($$select send_public_message('مرحبا')$$, '22023', 'account_banned', 'nor write in the public chat');

-- Lifted
select pg_temp.as_('00000000-0000-0000-0000-0000000000b2');
select admin_unban_account('00000000-0000-0000-0000-0000000000b3');
select ok((admin_account_detail('00000000-0000-0000-0000-0000000000b3') -> 'bans' -> 0 ->> 'lifted_at') is not null,
          'the history shows the lifted ban');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b3');
select lives_ok($$select join_room((select v from t where k = 'code'), 'عاد')$$, 'after the lift the player plays again');

select * from finish();
rollback;
