-- New accounts get a default "prefix number" name and can chat without
-- setting one; the prefix comes from the dashboard setting.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(6);

update app_settings set value = '"بطل"' where key = 'accounts.default_name_prefix';
update app_settings set value = '0' where key = 'chat.min_interval_ms';

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000d001', 'authenticated', 'authenticated', 'n1@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000d002', 'authenticated', 'authenticated', 'n2@test.local', false, '00000000-0000-0000-0000-000000000000');

select matches(
  (select display_name from profiles where id = '00000000-0000-0000-0000-00000000d001'),
  '^بطل [0-9]+$', 'a new account gets the prefix and a number');
select isnt(
  (select display_name from profiles where id = '00000000-0000-0000-0000-00000000d001'),
  (select display_name from profiles where id = '00000000-0000-0000-0000-00000000d002'),
  'default names are unique');
select is((select count(*)::int from profiles where display_name is null), 0, 'no account is left without a name');
select doesnt_match(
  (select display_name from profiles where id = '00000000-0000-0000-0000-00000000d001'),
  '@', 'the email is never used as a name');

select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-00000000d001', 'role', 'authenticated')::text, true);
select set_config('role', 'authenticated', true);
select lives_ok($$select send_public_message('السلام عليكم')$$, 'a player with the default name can chat');
select lives_ok($$select update_my_profile(display_name => 'فهد')$$, 'the player can still choose a name');

select * from finish();
rollback;
