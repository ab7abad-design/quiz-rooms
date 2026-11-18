-- Rewarded ads (confirmed views, daily progress and limit, one-match
-- reward) and test purchases.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(13);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000d701', 'authenticated', 'authenticated', 'ads@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000d702', 'authenticated', 'authenticated', 'tester@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000d703', 'authenticated', 'authenticated', null, true, '00000000-0000-0000-0000-000000000000');
insert into staff_roles (id, name) values ('00000000-0000-0000-0000-00000000d7f1', '{"ar": "مجرّب"}');
insert into role_permissions values ('00000000-0000-0000-0000-00000000d7f1', 'game.test_mode');
insert into staff_members (user_id, role_id) values ('00000000-0000-0000-0000-00000000d702', '00000000-0000-0000-0000-00000000d7f1');

update app_settings set value = 'true' where key = 'ads.enabled';
update app_settings set value = '3' where key = 'ads.required_views';
update app_settings set value = '1' where key = 'ads.daily_limit';
update app_settings set value = '"match"' where key = 'ads.reward_kind';
update app_settings set value = '["guest", "normal"]' where key = 'ads.audiences';
update app_settings set value = '["max_rounds"]' where key = 'ads.unlocked_features';

create or replace function pg_temp.as_(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.gold_rounds() returns int language sql as $$
  select (tier_limits((select id from tiers where key = 'gold')) ->> 'max_rounds')::int $$;
create or replace function pg_temp.normal_rounds() returns int language sql as $$
  select (tier_limits((select id from tiers where key = 'normal')) ->> 'max_rounds')::int $$;

-- --- Ads ---------------------------------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000d701');
select throws_ok($q$select ad_test_view()$q$, '42501', null, 'only test accounts skip the ad network');
select pg_temp.root();
select ad_ssv_view('00000000-0000-0000-0000-00000000d701', 'txn-1', 'unit');
select ad_ssv_view('00000000-0000-0000-0000-00000000d701', 'txn-1', 'unit');
select is((ad_status('00000000-0000-0000-0000-00000000d701') ->> 'watched')::int, 1, 'a confirmed view counts once');
select ad_ssv_view('00000000-0000-0000-0000-00000000d701', 'txn-2', 'unit');
select is(ad_status('00000000-0000-0000-0000-00000000d701') -> 'active', 'null'::jsonb, 'two of three: no reward yet');
select ad_ssv_view('00000000-0000-0000-0000-00000000d701', 'txn-3', 'unit');
select is(ad_status('00000000-0000-0000-0000-00000000d701') -> 'active' ->> 'kind', 'match', 'the third view earns one gold match');
select is(user_limit('00000000-0000-0000-0000-00000000d701', 'max_rounds'), pg_temp.gold_rounds(),
          'the reward unlocks the chosen gold features');

select pg_temp.as_('00000000-0000-0000-0000-00000000d701');
select create_room('quick', jsonb_build_object('group_ids', jsonb_build_array(
  (select id from question_groups where mode_id is null and enabled order by sort limit 1))));
select pg_temp.root();
select ok((select consumed_at is not null from ad_rewards where user_id = '00000000-0000-0000-0000-00000000d701'),
          'the next room uses the match');
select is(user_limit('00000000-0000-0000-0000-00000000d701', 'max_rounds'), pg_temp.gold_rounds(),
          'perks last while that room is open');
update rooms set status = 'closed' where created_by = '00000000-0000-0000-0000-00000000d701';
select is(user_limit('00000000-0000-0000-0000-00000000d701', 'max_rounds'), pg_temp.normal_rounds(),
          'and end with it');

select ad_ssv_view('00000000-0000-0000-0000-00000000d701', 'txn-' || i, 'unit') from generate_series(4, 6) i;
select is((ad_status('00000000-0000-0000-0000-00000000d701') ->> 'rewards_today')::int, 1, 'the daily limit holds');
select ok((ad_status('00000000-0000-0000-0000-00000000d703') ->> 'eligible')::boolean, 'guests may watch ads');

-- --- Purchases ---------------------------------------------------------------------------
select pg_temp.as_('00000000-0000-0000-0000-00000000d701');
select throws_ok($q$select test_purchase((select id from store_products where product_id = 'gold_monthly' and store = 'google'))$q$,
                 '42501', null, 'test purchases are for test accounts only');
select pg_temp.as_('00000000-0000-0000-0000-00000000d702');
select is(test_purchase((select id from store_products where product_id = 'gold_monthly' and store = 'google'))
            -> 'tier' ->> 'key', 'gold', 'a test purchase grants gold');
select ok((my_tier() ->> 'expires_at')::timestamptz between now() + interval '29 days' and now() + interval '31 days',
          'for the plan''s 30 days');

select * from finish();
rollback;
