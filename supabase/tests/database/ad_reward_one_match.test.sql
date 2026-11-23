-- A one-match ad reward lasts one match: «العب مرة أخرى» does not bring it
-- back, and the replayed room is back inside the host's own limits.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(6);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000e901', 'authenticated', 'authenticated', 'adr@test.local', false, '00000000-0000-0000-0000-000000000000'),
  ('00000000-0000-0000-0000-00000000e902', 'authenticated', 'authenticated', 'adr2@test.local', false, '00000000-0000-0000-0000-000000000000');
update app_settings set value = 'true' where key = 'ads.enabled';

create temp table t (k text primary key, v text);
grant all on t to public;
with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة الإعلان"}', 989) returning id)
insert into t select 'group', id from x;
insert into t values ('base_rounds', user_limit('00000000-0000-0000-0000-00000000e901', 'max_rounds')::text);
insert into ad_rewards (user_id, kind) values ('00000000-0000-0000-0000-00000000e901', 'match');
insert into t values ('perk_rounds', user_limit('00000000-0000-0000-0000-00000000e901', 'max_rounds')::text);

create or replace function pg_temp.as_(n int) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-0000-0000-00000000e90' || n, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.room() returns uuid language sql as $$
  select id from rooms where code = (select v from t where k = 'code') $$;

-- The host creates a room with the reward's extra rounds.
select pg_temp.as_(1);
insert into t values ('code', create_room('quick', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group')),
  'rounds', (select v::int from t where k = 'perk_rounds'))));
select join_room((select v from t where k = 'code'), 'أ');
select pg_temp.as_(2); select join_room((select v from t where k = 'code'), 'ب');
select pg_temp.root();

select ok((ad_active_reward('00000000-0000-0000-0000-00000000e901')).id is not null,
          'the reward counts while its match is on');

update rooms set status = 'finished', finished_at = now() where id = pg_temp.room();
select ok((select ended_at is not null from ad_rewards where user_id = '00000000-0000-0000-0000-00000000e901'),
          'the match ended: the reward is spent');
select ok((ad_active_reward('00000000-0000-0000-0000-00000000e901')).id is null,
          'and no longer counts');

select pg_temp.as_(1); select play_again(pg_temp.room());
select pg_temp.as_(2); select play_again(pg_temp.room());
select pg_temp.root();
select is((select status from rooms where id = pg_temp.room()), 'waiting', 'the room starts over');
select ok((ad_active_reward('00000000-0000-0000-0000-00000000e901')).id is null,
          'playing again does not bring the reward back');
select is((select rounds from rooms where id = pg_temp.room()), (select least(v::int, (select v::int from t where k = 'perk_rounds')) from t where k = 'base_rounds'),
          'the replay keeps to the host''s own number of rounds');

select * from finish();
rollback;
