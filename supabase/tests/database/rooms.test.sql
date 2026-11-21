-- Rooms: create within limits, join, picks, ready/countdown/start, teams,
-- kick by vote, host transfer, absence.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(39);

insert into auth.users (id, aud, role, email, is_anonymous, instance_id)
select ('00000000-0000-0000-0000-0000000000d' || n)::uuid, 'authenticated', 'authenticated', null, true,
       '00000000-0000-0000-0000-000000000000'
from generate_series(1, 5) n;

create or replace function pg_temp.as_(n int) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-0000-0000-0000000000d' || n, 'role', 'authenticated')::text, true);
  select set_config('role', 'authenticated', true);
$$;
create or replace function pg_temp.root() returns void language sql as $$
  select set_config('role', 'postgres', true);
  select set_config('request.jwt.claims', '', true);
$$;
create or replace function pg_temp.uid(n int) returns uuid language sql as $$
  select ('00000000-0000-0000-0000-0000000000d' || n)::uuid
$$;
create temp table t (k text primary key, v text);
grant all on t to public;
create or replace function pg_temp.geo() returns jsonb language sql as $$
  select jsonb_build_array((select id from public.question_groups where name ->> 'ar' = 'جغرافيا'))
$$;
create or replace function pg_temp.cat(cat_name text) returns uuid language sql as $$
  select id from public.question_categories where name ->> 'ar' = cat_name
$$;
create or replace function pg_temp.room() returns uuid language sql as $$
  select v::uuid from t where k = 'room'
$$;

-- --- Creating -------------------------------------------------------------
select pg_temp.as_(1);
select throws_ok($$select create_room('quick', jsonb_build_object('group_ids', '[]'::jsonb))$$,
                 '22023', 'no_groups', 'a room needs at least one group');
select throws_ok($$select create_room('quick', jsonb_build_object('group_ids', pg_temp.geo(), 'rounds', 999))$$,
                 '22023', 'bad_rounds', 'rounds above the tier limit are refused');
select throws_ok($$select create_room('quick', jsonb_build_object('group_ids', pg_temp.geo(), 'max_players', 99))$$,
                 '22023', 'bad_max_players', 'players above the tier limit are refused');
insert into t values ('code', create_room('quick', jsonb_build_object(
  'group_ids', pg_temp.geo(), 'rounds', 5, 'question_time_ms', 15000, 'max_players', 3)));
select is(length((select v from t where k = 'code')), 6, 'room code has the configured length');
select is((select count(*)::int from rooms), 0, 'creator does not see the room before joining');

-- --- Joining --------------------------------------------------------------
insert into t values ('room', join_room((select v from t where k = 'code'), 'سعد'));
select is((room_state(pg_temp.room()) -> 'room' ->> 'host_id')::uuid, pg_temp.uid(1), 'creator is host');
select throws_ok($$select join_room((select v from t where k = 'code'), repeat('ا', 50))$$,
                 '22023', 'name_length', 'long names are refused');
select pg_temp.as_(2);
select is(join_room(lower((select v from t where k = 'code')), 'فهد'), pg_temp.room(), 'code is case-insensitive');
select ok(exists (select 1 from list_rooms('quick') where id = pg_temp.room()), 'public room is listed');
select pg_temp.as_(3);
select lives_ok($$select join_room((select v from t where k = 'code'), 'نورة')$$, 'third player joins');
select pg_temp.as_(4);
select throws_ok($$select join_room((select v from t where k = 'code'), 'خالد')$$,
                 '22023', 'room_full', 'a full room refuses new players');

-- --- Picks and ready ------------------------------------------------------
select pg_temp.as_(2);
select throws_ok($$select set_ready(pg_temp.room(), true)$$, '22023', 'pick_first', 'pick a category before ready');
select throws_ok($$select pick_categories(pg_temp.room(), array[pg_temp.cat('عواصم'), pg_temp.cat('أعلام')])$$,
                 '22023', 'too_many_picks', 'quick mode: one category each');
select throws_ok($$select pick_categories(pg_temp.room(), array[pg_temp.cat('أفلام')])$$,
                 '22023', 'bad_category', 'only categories from the room''s groups');
select lives_ok($$select pick_categories(pg_temp.room(), array[pg_temp.cat('عواصم')])$$, 'player picks');
select lives_ok($$select set_ready(pg_temp.room(), true)$$, 'player is ready');
select ok((room_state(pg_temp.room()) -> 'room' ->> 'ready_deadline') is not null, 'first ready starts the countdown');

select pg_temp.as_(3);
select lives_ok($$select pick_categories(pg_temp.room(), array[pg_temp.cat('عواصم')])$$,
                'quick mode allows the same category twice');

-- --- Kick by vote (needs 75% of the others) --------------------------------
select pg_temp.as_(2);
select throws_ok($$select vote_kick(pg_temp.room(), pg_temp.uid(2))$$, '22023', 'cannot_kick_self', 'no self kick');
insert into t values ('vote', vote_kick(pg_temp.room(), pg_temp.uid(3)));
select is((select (v ->> 'yes')::int from jsonb_array_elements(room_state(pg_temp.room()) -> 'votes') v), 1,
          'one yes vote so far');
select ok(exists (select 1 from room_players where room_id = pg_temp.room() and user_id = pg_temp.uid(3)),
          '1 of 2 voters is not enough');
select pg_temp.as_(2);
select lives_ok($$select vote_kick(pg_temp.room(), pg_temp.uid(3))$$, 'voting twice changes nothing');
select pg_temp.as_(1);
select lives_ok($$select vote_kick(pg_temp.room(), pg_temp.uid(3))$$, 'second voter agrees');
select pg_temp.root();
select is((select status from room_players where room_id = pg_temp.room() and user_id = pg_temp.uid(3)), 'kicked',
          '2 of 2 voters kick the player');
select pg_temp.as_(3);
select throws_ok($$select join_room((select v from t where k = 'code'), 'نورة')$$, '22023', 'banned',
                 'a kicked player cannot come back');

-- --- Host leaves: the longest-present player becomes host ------------------
select pg_temp.as_(1);
select lives_ok($$select leave_room(pg_temp.room())$$, 'host leaves');
select pg_temp.as_(2);
select is((room_state(pg_temp.room()) -> 'room' ->> 'host_id')::uuid, pg_temp.uid(2), 'host role moves on');

-- --- Start when everyone is ready ------------------------------------------
select pg_temp.as_(4);
select lives_ok($$select join_room((select v from t where k = 'code'), 'خالد')$$, 'a new player joins');
select pg_temp.root();
select is((select countdown_resets from rooms where id = pg_temp.room()), 1, 'a newcomer restarts the countdown once');
select pg_temp.as_(4);
select lives_ok($$select pick_categories(pg_temp.room(), array[pg_temp.cat('معالم')])$$, 'newcomer picks');
select lives_ok($$select set_ready(pg_temp.room(), true)$$, 'newcomer is ready');
select pg_temp.root();
select is((select status from rooms where id = pg_temp.room()), 'playing', 'all ready: the game starts');

-- --- Teams in a fresh room -----------------------------------------------------
select pg_temp.as_(5);
insert into t values ('code2', create_room('quick', jsonb_build_object('group_ids', pg_temp.geo())));
update t set v = join_room((select v from t where k = 'code2'), 'هند') where k = 'room';
select pg_temp.as_(2);
select lives_ok($$select join_room((select v from t where k = 'code2'), 'فهد')$$, 'second player joins room 2');
select throws_ok($$select set_teams(pg_temp.room(), true, 2)$$, '42501', null, 'only the host turns teams on');
select pg_temp.as_(5);
select throws_ok($$select set_teams(pg_temp.room(), true, 6)$$, '22023', 'bad_team_count', 'teams above the tier limit');
select lives_ok($$select set_teams(pg_temp.room(), true, 2)$$, 'host turns teams on');
select pg_temp.as_(2);
select lives_ok($$select pick_categories(pg_temp.room(), array[pg_temp.cat('عواصم')])$$, 'pick in team mode');
-- Step 23: turning teams on places everyone in a team at once (no «choose a team first»).
select ok((select team is not null from room_players where room_id = pg_temp.room() and user_id = pg_temp.uid(2)),
          'turning teams on places everyone in a team');

-- --- Absence --------------------------------------------------------------------
select pg_temp.root();
update room_players set last_seen_at = now() - interval '1 hour' where room_id = pg_temp.room() and user_id = pg_temp.uid(5);
select rooms_tick();
select is((select host_id from rooms where id = pg_temp.room()), pg_temp.uid(2),
          'a long-absent host is removed and the host role moves on');

select * from finish();
rollback;
