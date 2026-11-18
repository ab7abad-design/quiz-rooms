-- Accounts: my_account, profile edits, guest handoff.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(16);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-0000000000c1', 'authenticated', 'authenticated', null, true, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-0000000000c2', 'authenticated', 'authenticated', 'reg@test.local', false, '00000000-0000-0000-0000-000000000000');

create or replace function pg_temp.login(uid text, anon boolean) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', uid, 'role', 'authenticated', 'is_anonymous', anon)::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.logout() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;

-- Guest with some stats.
update player_stats set matches = 4, wins = 1, answers_total = 20, answers_correct = 15
 where user_id = '00000000-0000-0000-0000-0000000000c1';
insert into player_stats_breakdown (user_id, mode_id, category_id, matches, answers_total, answers_correct)
select '00000000-0000-0000-0000-0000000000c1', (select id from game_modes where key = 'quick'),
       (select id from question_categories where name ->> 'ar' = 'عواصم'), 4, 20, 15;

select pg_temp.login('00000000-0000-0000-0000-0000000000c1', true);
select is((my_account() ->> 'is_guest')::boolean, true, 'guest is flagged as guest');
select is((my_account() -> 'stats' ->> 'correct_pct')::int, 75, 'correct percentage is computed');
select is(my_account() -> 'stats' -> 'best_category' ->> 'ar', 'عواصم', 'best category is named');
select is(my_account() -> 'tier' -> 'tier' ->> 'key', 'guest', 'guest tier');

select lives_ok($$select update_my_profile(display_name => '  أبو   فهد ')$$, 'guest sets a name');
select is((select display_name from profiles where id = '00000000-0000-0000-0000-0000000000c1'), 'أبو فهد', 'name is trimmed and spaces collapsed');
select throws_ok($$select update_my_profile(display_name => repeat('ا', 50))$$, '22023', 'name_length', 'too long a name is rejected');
select throws_ok($$select update_my_profile(custom_avatar_path => '00000000-0000-0000-0000-0000000000c1/x.png')$$,
                 '42501', null, 'guests cannot set a custom photo');
select throws_ok($$select update_my_profile(custom_avatar_path => 'someone-else/x.png')$$,
                 '42501', null, 'a photo outside your folder is refused');

create temp table tok as select create_guest_handoff() as t;
grant select on tok to authenticated;
select pg_temp.logout();

-- The same person signs in on an existing registered account.
select pg_temp.login('00000000-0000-0000-0000-0000000000c2', false);
select is((my_account() ->> 'is_guest')::boolean, false, 'registered account is not a guest');
select throws_ok($$select create_guest_handoff()$$, '42501', null, 'registered users cannot create handoffs');
select is(claim_guest_handoff((select t from tok)), true, 'handoff is claimed');
select is((my_account() -> 'stats' ->> 'matches')::int, 4, 'guest matches moved to the account');
select is(claim_guest_handoff((select t from tok)), false, 'a handoff cannot be claimed twice');
select pg_temp.logout();

select is((select matches from player_stats where user_id = '00000000-0000-0000-0000-0000000000c1'), 0,
          'the guest keeps nothing after the handoff');
select is((select answers_correct from player_stats_breakdown where user_id = '00000000-0000-0000-0000-0000000000c2'), 15,
          'category stats moved too');

select * from finish();
rollback;
