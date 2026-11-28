-- «حسب النمط»: one question format, chosen at creation, for every round.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(12);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000ea01', 'authenticated', 'authenticated', 'bf@test.local', false, '00000000-0000-0000-0000-000000000000');

create temp table t (k text primary key, v text);
grant all on t to public;
with x as (insert into question_groups (name, sort) values ('{"ar": "مجموعة النمط"}', 988) returning id)
insert into t select 'group', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "خيارات فقط"}', 10 from t where k = 'group' returning id)
insert into t select 'mcq_cat', id from x;
with x as (insert into question_categories (group_id, name, sort)
  select v::uuid, '{"ar": "كتابة فقط"}', 20 from t where k = 'group' returning id)
insert into t select 'typed_cat', id from x;

create or replace function pg_temp.add_q(cat text, fmt text, n int) returns void language plpgsql as $$
declare q uuid;
begin
  insert into questions (category_id, format_key, level, prompt, status)
  values ((select v::uuid from t where k = cat), fmt, 1, 'سؤال النمط ' || fmt || n, 'approved') returning id into q;
  if fmt = 'mcq' then
    insert into question_answers (question_id, position, text, is_correct)
    select q, i, 'خيار ' || i, i = 1 from generate_series(1, 4) i;
  else
    insert into question_answers (question_id, position, text, is_correct) values (q, 1, 'جواب', true);
  end if;
  insert into question_modes (question_id, mode_id) select q, id from game_modes where key = 'by_format';
end $$;
select pg_temp.add_q('mcq_cat', 'mcq', i) from generate_series(1, 3) i;
select pg_temp.add_q('typed_cat', 'typed', i) from generate_series(1, 3) i;

select is((select name ->> 'ar' from game_modes where key = 'by_format'), 'حسب النمط', 'the top-ten mode is now «حسب النمط»');
select ok(not exists (select 1 from game_modes where key = 'top_ten'), 'no mode keeps the old key');
select is((select count(*)::int from mode_components c join game_modes m on m.id = c.mode_id
            where m.key = 'by_format' and c.component_kind = 'format' and c.enabled), 5, 'all five formats are on');
select ok(not exists (select 1 from mode_components c join game_modes m on m.id = c.mode_id
                       where m.key = 'by_format' and c.component_kind = 'addon' and c.enabled), 'no extra rules');
select ok(exists (select 1 from mode_components c join game_modes m on m.id = c.mode_id
                   where m.key = 'by_format' and c.component_kind = 'lifeline' and c.enabled), 'lifelines are on');

select set_config('request.jwt.claims',
  json_build_object('sub', '00000000-0000-0000-0000-00000000ea01', 'role', 'authenticated')::text, true);
select set_config('role', 'authenticated', true);

select throws_ok($$select create_room('by_format', jsonb_build_object(
  'group_ids', jsonb_build_array((select v from t where k = 'group'))))$$, '22023', 'bad_format', 'a format must be chosen');
select throws_ok($$select create_room('by_format', jsonb_build_object('format_key', 'nonsense',
  'group_ids', jsonb_build_array((select v from t where k = 'group'))))$$, '22023', 'bad_format', 'an unknown format is refused');

insert into t values ('code', create_room('by_format', jsonb_build_object('format_key', 'mcq', 'rounds', 2,
  'group_ids', jsonb_build_array((select v from t where k = 'group')))));
select join_room((select v from t where k = 'code'), 'أ');
create or replace function pg_temp.room() returns uuid language plpgsql as $$
declare id uuid; was text := current_setting('role');
begin
  perform set_config('role', 'postgres', true);
  select r.id into id from rooms r where r.code = (select v from t where k = 'code');
  perform set_config('role', was, true);
  return id;
end $$;

select is((select format_key from list_rooms('by_format') where code = (select v from t where k = 'code')), 'mcq',
          'the rooms list says the format');
select ok((select v::uuid from t where k = 'mcq_cat') in (select room_categories(pg_temp.room()))
          and (select v::uuid from t where k = 'typed_cat') not in (select room_categories(pg_temp.room())),
          'the waiting room offers only categories with questions of the format');

select set_config('role', 'postgres', true);
insert into room_rounds (room_id, round, category_id) values
  (pg_temp.room(), 1, (select v::uuid from t where k = 'typed_cat')),
  (pg_temp.room(), 2, (select v::uuid from t where k = 'mcq_cat'));
select ok(game_draw_round(pg_temp.room(), 1) and game_draw_round(pg_temp.room(), 2), 'both rounds draw a question');
select is((select array_agg(distinct format_key) from room_rounds where room_id = pg_temp.room()), array['mcq'],
          'every round is the chosen format, even where the planned category had none');
select is((select count(*)::int from room_rounds where room_id = pg_temp.room() and cardinality(addons) > 0), 0,
          'and no round has extra rules');

select * from finish();
rollback;
