-- Step 23, batch B5: palettes, character parts, the player's character,
-- setting choices, text colour/hide and who may change the look.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(14);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id) values
  ('00000000-0000-0000-0000-00000000a201', 'authenticated', 'authenticated', 'ia@test.local', false, '00000000-0000-0000-0000-000000000000');

create or replace function pg_temp.as_player() returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-0000-0000-00000000a201', 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;

-- --- Seeds ---------------------------------------------------------------------------------
select is((select count(*)::int from theme_palettes), 3, 'three palettes to start with');
select is((select value #>> '{}' from app_settings where key = 'theme.palette'), 'violet', 'violet is the default');
select is((select array[count(*) filter (where kind = 'color'), count(*) filter (where kind = 'face'),
                        count(*) filter (where kind = 'extra')]::int[] from avatar_parts),
          array[10, 8, 6], 'the approved parts: 10 colours, 8 faces, 6 extras');
select is((select count(*)::int from avatar_parts where gold), 6, 'six of them are gold-only');
select is((select input from app_settings where key = 'ads.reward_kind'), 'select',
          'settings with known values get a dropdown');
select is((select jsonb_array_length(choices) from app_settings where key = 'awards.enabled'), 3,
          'and their choices');

-- --- The player's character ---------------------------------------------------------------
select pg_temp.as_player();
select lives_ok($q$select set_my_bot('pink', 'wink', 'glasses')$q$, 'a free character is saved');
select is((select bot ->> 'face' from profiles where id = '00000000-0000-0000-0000-00000000a201'), 'wink',
          'on the profile');
select throws_ok($q$select set_my_bot('gold', 'wink', 'none')$q$, '22023', 'bad_character',
                 'a gold colour needs the gold tier');
select throws_ok($q$select set_my_bot('pink', 'no_such_face', 'none')$q$, '22023', 'bad_character',
                 'unknown parts are refused');

-- --- Who may change the look ---------------------------------------------------------------
select throws_ok($q$insert into theme_palettes (key, name, colors) values ('x', '{"ar": "x"}', '{}')$q$,
                 '42501', null, 'players cannot add palettes');
select is((select count(*)::int from avatar_parts), 24, 'players read the parts');
select pg_temp.root();
update avatar_parts set enabled = false where kind = 'extra' and key = 'headphones';
select pg_temp.as_player();
select is((select count(*)::int from avatar_parts where kind = 'extra'), 5, 'a part switched off disappears');

-- --- Texts --------------------------------------------------------------------------------
select pg_temp.root();
select throws_ok($q$update ui_texts set color = 'red' where key = 'room.kicked'$q$, '23514', null,
                 'a text colour must be a #RRGGBB code');

select * from finish();
rollback;
