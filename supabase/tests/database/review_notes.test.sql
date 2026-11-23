-- Step 23 review: teams chosen on the create page, mode pictures and steps,
-- the look settings.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(10);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000e701', 'authenticated', 'authenticated', 'rv@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;
with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة المراجعة"}', 991) returning id)
insert into t select 'group', id from x;
insert into t values ('max_teams', user_limit('00000000-0000-0000-0000-00000000e701', 'max_teams')::text);

select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-0000-0000-00000000e701', 'role', 'authenticated')::text, true);
select set_config('role', 'authenticated', true);

create or replace function pg_temp.room(settings jsonb, mode text default 'quick') returns rooms language plpgsql as $$
declare rcode text; r rooms;
begin
  rcode := create_room(mode, settings || jsonb_build_object(
    'group_ids', jsonb_build_array((select v from t where k = 'group'))));
  -- The creator is not a member until joining: read the room as the owner.
  perform set_config('role', 'postgres', true);
  select * into r from rooms where code = rcode;
  perform set_config('role', 'authenticated', true);
  return r;
end $$;

select is((select array[(r).teams_enabled::text, (r).team_count::text]
             from (select pg_temp.room('{"teams": true, "team_count": 2}') r) x),
          array['true', '2'], 'the creator turns teams on where the mode starts solo');
select throws_ok(format($q$select pg_temp.room('{"teams": true, "team_count": %s}')$q$,
                        (select v::int + 1 from t where k = 'max_teams')),
                 '22023', 'bad_team_count', 'never more teams than the tier allows');
select is((select (r).teams_enabled from (select pg_temp.room('{"teams": false}', 'board') r) x),
          false, 'the creator may play the board solo');
select is((select (r).teams_enabled from (select pg_temp.room('{}', 'board') r) x),
          true, 'no choice: the mode''s default (the board starts with teams)');
select throws_ok($$select pg_temp.room('{"teams": true, "team_count": 1}')$$, '22023', 'bad_team_count',
                 'one team is no teams');
select throws_ok($$select pg_temp.room('{"teams": true, "team_count": 5, "max_players": 4}')$$, '22023', 'bad_team_count',
                 'never more teams than seats');

select set_config('role', 'postgres', true);
select ok((select how_steps = '[]'::jsonb and cover_path is null from game_modes where key = 'quick'),
          'modes start with no picture and no steps');
select throws_ok($$update game_modes set how_steps = '{"ar": "x"}' where key = 'quick'$$, '23514', null,
                 'the steps are a list');
select is((select count(*)::int from pg_policies where tablename = 'objects' and policyname like 'app_assets_modes_%'),
          3, 'mode pictures can be uploaded, replaced and removed by game setup staff');
select is((select count(*)::int from app_settings
            where is_public and (key = 'theme.picked_color' or key = 'theme.nav_button_color' or key like 'theme.nav_icon_%')),
          7, 'the look settings reach the app');

select * from finish();
rollback;
