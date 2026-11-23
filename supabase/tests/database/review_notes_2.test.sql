-- Step 23 review, round 2: every room on the rooms page, and only playable
-- categories in the waiting room.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(6);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000e801', 'authenticated', 'authenticated', 'rv2@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;
with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة المراجعة ٢"}', 990) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فيها أسئلة"}', 10 from t where k = 'group' returning id)
insert into t select 'full', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "فارغة"}', 20 from t where k = 'group' returning id)
insert into t select 'empty', id from x;
with x as (insert into questions (category_id, format_key, level, prompt, status)
  select v::uuid, 'typed', 1, 'سؤال المراجعة ٢', 'approved' from t where k = 'full' returning id)
insert into question_modes (question_id, mode_id) select x.id, m.id from x, game_modes m where m.key = 'quick';

select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-0000-0000-00000000e801', 'role', 'authenticated')::text, true);
select set_config('role', 'authenticated', true);

insert into t values ('quick', create_room('quick',
  jsonb_build_object('group_ids', jsonb_build_array((select v from t where k = 'group')))));
select join_room((select v from t where k = 'quick'), 'أ');
create or replace function pg_temp.quick_room() returns uuid language plpgsql as $$
declare id uuid;
begin
  perform set_config('role', 'postgres', true);
  select r.id into id from rooms r where r.code = (select v from t where k = 'quick');
  perform set_config('role', 'authenticated', true);
  return id;
end $$;

select ok(exists (select 1 from list_rooms('') where code = (select v from t where k = 'quick') and mode_key = 'quick'),
          'an empty mode lists every mode''s rooms, each with its mode');
select ok(exists (select 1 from list_rooms('quick') where code = (select v from t where k = 'quick')),
          'one mode still lists only its rooms');
select ok(not exists (select 1 from list_rooms('board') where code = (select v from t where k = 'quick')),
          'another mode does not');

select ok((select v::uuid from t where k = 'full') in (select room_categories(pg_temp.quick_room())),
          'a category with an approved question for the mode shows');
select ok((select v::uuid from t where k = 'empty') not in (select room_categories(pg_temp.quick_room())),
          'an empty category is hidden');

select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-0000-0000-00000000e899', 'role', 'authenticated')::text, true);
select throws_ok($$select room_categories(pg_temp.quick_room())$$, '42501', null,
                 'only the room''s players ask');

select * from finish();
rollback;
