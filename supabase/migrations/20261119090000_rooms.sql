-- Step 17 (rooms): list, creator settings, join (name + avatar), waiting
-- room (category picks, ready + countdown), teams, kick by vote, absence.
-- Players never write these tables: every change goes through a function
-- that checks the rules. Members get a realtime signal on any change.

create extension if not exists pg_cron with schema pg_catalog;

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('room.code_length', '6', 'int', 'rooms', '{"ar": "طول كود الغرفة"}', false),
  ('room.min_players', '2', 'int', 'rooms', '{"ar": "أقل عدد لاعبين لبدء اللعبة"}', true),
  ('room.question_time_min_ms', '5000', 'int', 'rooms', '{"ar": "أقل وقت للسؤال يختاره المنشئ"}', true),
  ('room.question_time_max_ms', '120000', 'int', 'rooms', '{"ar": "أكثر وقت للسؤال يختاره المنشئ"}', true),
  ('room.question_time_step_ms', '5000', 'int', 'rooms', '{"ar": "خطوة تغيير وقت السؤال"}', true),
  ('room.category_count_default', '6', 'int', 'rooms', '{"ar": "عدد الفئات الافتراضي في لوحة الفئات"}', true),
  ('room.list_limit', '50', 'int', 'rooms', '{"ar": "أقصى عدد غرف في القائمة"}', true),
  ('room.list_refresh_ms', '5000', 'int', 'rooms', '{"ar": "تحديث قائمة الغرف كل"}', true),
  ('room.empty_close_ms', '60000', 'int', 'rooms', '{"ar": "إغلاق الغرفة الفارغة بعد"}', false)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------
create table public.rooms (
  id               uuid primary key default gen_random_uuid(),
  code             text not null unique,
  mode_id          uuid not null references public.game_modes (id),
  host_id          uuid references auth.users (id) on delete set null,
  created_by       uuid references auth.users (id) on delete set null,
  status           text not null default 'waiting' check (status in ('waiting', 'playing', 'finished', 'closed')),
  is_private       boolean not null default false,
  group_ids        uuid[] not null,
  question_time_ms int not null check (question_time_ms > 0),
  rounds           int check (rounds > 0),
  category_count   int check (category_count > 0),
  max_players      int not null check (max_players >= 2),
  lifelines        boolean not null default false,
  teams_enabled    boolean not null default false,
  team_count       int not null default 2 check (team_count >= 2),
  ready_deadline   timestamptz,
  countdown_resets int not null default 0,
  closed_by        uuid references auth.users (id) on delete set null,
  created_at       timestamptz not null default now(),
  started_at       timestamptz,
  finished_at      timestamptz
);
create index rooms_list_idx on public.rooms (mode_id, created_at desc) where status = 'waiting' and not is_private;

create table public.room_players (
  room_id      uuid not null references public.rooms (id) on delete cascade,
  user_id      uuid not null references auth.users (id) on delete cascade,
  display_name text not null,
  avatar_id    uuid references public.avatars (id) on delete set null,
  team         int,
  team_leader  boolean not null default false,
  is_ready     boolean not null default false,
  status       text not null default 'active' check (status in ('active', 'left', 'kicked')),
  joined_at    timestamptz not null default now(),
  left_at      timestamptz,
  last_seen_at timestamptz not null default now(),
  primary key (room_id, user_id)
);
create index room_players_user_idx on public.room_players (user_id) where status = 'active';

create table public.room_category_picks (
  room_id     uuid not null references public.rooms (id) on delete cascade,
  user_id     uuid not null references auth.users (id) on delete cascade,
  category_id uuid not null references public.question_categories (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (room_id, user_id, category_id)
);

create table public.kick_votes (
  id          uuid primary key default gen_random_uuid(),
  room_id     uuid not null references public.rooms (id) on delete cascade,
  target_id   uuid not null references auth.users (id) on delete cascade,
  started_by  uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  result      text check (result in ('kicked', 'cancelled')),
  resolved_at timestamptz
);
create unique index kick_votes_open_uq on public.kick_votes (room_id, target_id) where result is null;

create table public.kick_ballots (
  vote_id    uuid not null references public.kick_votes (id) on delete cascade,
  voter_id   uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (vote_id, voter_id)
);

create table public.room_bans (
  room_id    uuid not null references public.rooms (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  reason     text not null check (reason in ('vote', 'moderator')),
  created_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
create or replace function public.room_member(room uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.room_players
                  where room_id = room and user_id = (select auth.uid()) and status = 'active')
$$;

create or replace function public.setting_int(setting_key text)
returns int
language sql
stable
security definer
set search_path = ''
as $$ select (public.setting(setting_key) #>> '{}')::numeric::int $$;
revoke execute on function public.setting_int(text) from public, anon, authenticated;

-- A user's tier limit as an int (max_players, max_rounds, ...).
create or replace function public.user_limit(uid uuid, feature text)
returns int
language sql
stable
security definer
set search_path = ''
as $$ select (public.tier_limits(public.effective_tier_id(uid)) ->> feature)::int $$;
revoke execute on function public.user_limit(uuid, text) from public, anon, authenticated;

create or replace function public.user_flag(uid uuid, feature text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$ select coalesce((public.tier_limits(public.effective_tier_id(uid)) ->> feature)::boolean, false) $$;
revoke execute on function public.user_flag(uuid, text) from public, anon, authenticated;

create or replace function public.gen_room_code()
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  -- No 0/O, 1/I/L: codes are read aloud and typed.
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  len int := public.setting_int('room.code_length');
  c text;
begin
  loop
    c := '';
    for i in 1..len loop
      c := c || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.rooms where code = c);
  end loop;
  return c;
end;
$$;
revoke execute on function public.gen_room_code() from public, anon, authenticated;

create or replace function public.room_error(reason text)
returns void
language plpgsql
set search_path = ''
as $$ begin raise exception '%', reason using errcode = '22023'; end; $$;

create or replace function public.require_uid()
returns uuid
language plpgsql
stable
set search_path = ''
as $$
declare uid uuid := (select auth.uid());
begin
  if uid is null then raise exception 'not signed in' using errcode = '42501'; end if;
  return uid;
end;
$$;

-- How many categories one player (or team leader) picks.
-- quick / top ten: 1. Board: category_count ÷ players (or ÷ teams).
create or replace function public.room_pick_quota(r public.rooms)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when m.delivery <> 'board_turns' then 1
    when r.teams_enabled then greatest(1, coalesce(r.category_count, 0) / r.team_count)
    else greatest(1, coalesce(r.category_count, 0) /
      greatest(1, (select count(*) from public.room_players p where p.room_id = r.id and p.status = 'active'))::int)
  end
  from public.game_modes m where m.id = r.mode_id
$$;
revoke execute on function public.room_pick_quota(public.rooms) from public, anon, authenticated;

-- Hands the host role to the longest-present active player (or closes the
-- room when nobody is left). Called only after the host actually left.
create or replace function public.room_after_leave(room uuid, leaver uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  next_host uuid;
begin
  update public.kick_votes set result = 'cancelled', resolved_at = now()
   where room_id = room and target_id = leaver and result is null;
  delete from public.room_category_picks where room_id = room and user_id = leaver;

  if not exists (select 1 from public.room_players where room_id = room and status = 'active') then
    update public.rooms set status = 'closed', finished_at = coalesce(finished_at, now())
     where id = room and status in ('waiting', 'playing');
    return;
  end if;
  if (select host_id from public.rooms where id = room) = leaver then
    select user_id into next_host from public.room_players
     where room_id = room and status = 'active' order by joined_at limit 1;
    update public.rooms set host_id = next_host where id = room;
  end if;
end;
$$;
revoke execute on function public.room_after_leave(uuid, uuid) from public, anon, authenticated;

-- Starts the game when everyone is ready or the countdown ran out.
create or replace function public.room_try_start(room uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  active int;
  ready int;
  unteamed int;
  teams_used int;
begin
  select * into r from public.rooms where id = room for update;
  if r.status <> 'waiting' then return false; end if;
  select count(*), count(*) filter (where is_ready), count(*) filter (where team is null),
         count(distinct team)
    into active, ready, unteamed, teams_used
    from public.room_players where room_id = room and status = 'active';

  if active < public.setting_int('room.min_players')
     or (r.teams_enabled and (unteamed > 0 or teams_used < 2)) then
    -- Not startable: a running countdown stops until someone is ready again.
    if r.ready_deadline is not null and r.ready_deadline <= now() then
      update public.rooms set ready_deadline = null where id = room;
      update public.room_players set is_ready = false where room_id = room;
    end if;
    return false;
  end if;

  if ready = active or (r.ready_deadline is not null and r.ready_deadline <= now()) then
    update public.rooms set status = 'playing', started_at = now(), ready_deadline = null where id = room;
    return true;
  end if;
  return false;
end;
$$;
revoke execute on function public.room_try_start(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Player actions
-- ---------------------------------------------------------------------------

-- settings = {group_ids, question_time_ms, rounds, category_count,
--             max_players, lifelines, is_private}; keys the mode does not let
-- the creator change are ignored and take defaults. Returns the room code.
create or replace function public.create_room(mode_key text, settings jsonb)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  m public.game_modes;
  opts jsonb;
  groups uuid[];
  qtime int;
  rounds int;
  cats int;
  players int;
  lifelines boolean;
  code text;
begin
  select * into m from public.game_modes where key = mode_key and enabled;
  if not found then perform public.room_error('mode_unavailable'); end if;
  opts := m.creator_options;

  groups := array(select jsonb_array_elements_text(coalesce(settings -> 'group_ids', '[]'))::uuid);
  if coalesce(array_length(groups, 1), 0) = 0 then perform public.room_error('no_groups'); end if;
  if exists (select 1 from unnest(groups) g
              where not exists (select 1 from public.question_groups q
                                 where q.id = g and q.enabled
                                   and q.mode_id is not distinct from (case when m.separate_bank then m.id end))) then
    perform public.room_error('bad_groups');
  end if;

  qtime := case when opts ? 'question_time' then (settings ->> 'question_time_ms')::int end;
  qtime := coalesce(qtime, public.setting_int('room.question_time_default_ms'));
  if qtime < public.setting_int('room.question_time_min_ms') or qtime > public.setting_int('room.question_time_max_ms') then
    perform public.room_error('bad_question_time');
  end if;

  if m.delivery = 'board_turns' then
    cats := coalesce(case when opts ? 'category_count' then (settings ->> 'category_count')::int end,
                     public.setting_int('room.category_count_default'));
    if cats < 1 or cats > public.user_limit(uid, 'board_categories') then
      perform public.room_error('bad_category_count');
    end if;
  else
    rounds := coalesce(case when opts ? 'rounds' then (settings ->> 'rounds')::int end,
                       public.setting_int('room.rounds_default'));
    if rounds < 1 or rounds > public.user_limit(uid, 'max_rounds') then
      perform public.room_error('bad_rounds');
    end if;
  end if;

  players := coalesce(case when opts ? 'max_players' then (settings ->> 'max_players')::int end,
                      public.user_limit(uid, 'max_players'));
  if players < public.setting_int('room.min_players') or players > public.user_limit(uid, 'max_players') then
    perform public.room_error('bad_max_players');
  end if;

  lifelines := opts ? 'lifelines' and coalesce((settings ->> 'lifelines')::boolean, false)
    and exists (select 1 from public.mode_components c
                 where c.mode_id = m.id and c.component_kind = 'lifeline' and c.enabled);

  code := public.gen_room_code();
  insert into public.rooms (code, mode_id, host_id, created_by, is_private, group_ids, question_time_ms,
                            rounds, category_count, max_players, lifelines)
  values (code, m.id, uid, uid, opts ? 'private' and coalesce((settings ->> 'is_private')::boolean, false),
          groups, qtime, rounds, cats, players, lifelines);
  return code;
end;
$$;
revoke execute on function public.create_room(text, jsonb) from public, anon;

-- Joins by code with this room's name and avatar. Returns the room id.
create or replace function public.join_room(room_code text, display_name text, avatar_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  name text := nullif(btrim(regexp_replace(coalesce(display_name, ''), '\s+', ' ', 'g')), '');
  was_member boolean;
  other record;
begin
  select * into r from public.rooms where code = upper(btrim(room_code)) for update;
  if not found or r.status in ('finished', 'closed') then perform public.room_error('room_not_found'); end if;
  if r.status <> 'waiting' then perform public.room_error('room_started'); end if;
  if exists (select 1 from public.room_bans where room_id = r.id and user_id = uid) then
    perform public.room_error('banned');
  end if;
  if name is null or char_length(name) > public.setting_int('profile.name_max_length') then
    perform public.room_error('name_length');
  end if;
  if avatar_id is not null and not exists (select 1 from public.avatars a where a.id = avatar_id and a.enabled) then
    perform public.room_error('bad_avatar');
  end if;

  was_member := exists (select 1 from public.room_players
                         where room_id = r.id and user_id = uid and status = 'active');
  if not was_member and (select count(*) from public.room_players
                          where room_id = r.id and status = 'active') >= r.max_players then
    perform public.room_error('room_full');
  end if;

  -- One room at a time: leave any other active room first.
  for other in select room_id from public.room_players
                where user_id = uid and status = 'active' and room_id <> r.id loop
    update public.room_players set status = 'left', left_at = now(), is_ready = false
     where room_id = other.room_id and user_id = uid;
    perform public.room_after_leave(other.room_id, uid);
  end loop;

  insert into public.room_players (room_id, user_id, display_name, avatar_id)
  values (r.id, uid, name, join_room.avatar_id)
  on conflict (room_id, user_id) do update set
    display_name = excluded.display_name, avatar_id = excluded.avatar_id,
    status = 'active', left_at = null, is_ready = false, team = null, team_leader = false,
    joined_at = case when public.room_players.status = 'active' then public.room_players.joined_at else now() end,
    last_seen_at = now();

  -- A newcomer restarts a running countdown (a limited number of times).
  if not was_member and r.ready_deadline is not null
     and r.countdown_resets < public.setting_int('timer.ready_countdown_resets') then
    update public.rooms set
      ready_deadline = now() + make_interval(secs => public.setting_int('timer.ready_countdown_ms') / 1000.0),
      countdown_resets = countdown_resets + 1
    where id = r.id;
  end if;
  return r.id;
end;
$$;
revoke execute on function public.join_room(text, text, uuid) from public, anon;

create or replace function public.leave_room(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare uid uuid := public.require_uid();
begin
  update public.room_players set status = 'left', left_at = now(), is_ready = false, team_leader = false
   where room_id = room and user_id = uid and status = 'active';
  if found then perform public.room_after_leave(room, uid); end if;
end;
$$;
revoke execute on function public.leave_room(uuid) from public, anon;

create or replace function public.pick_categories(room uuid, category_ids uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  m public.game_modes;
  me public.room_players;
  board boolean;
  picks uuid[] := array(select distinct unnest(coalesce(category_ids, '{}')));
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  select * into me from public.room_players where room_id = room and user_id = uid and status = 'active';
  if not found then raise exception 'not a member' using errcode = '42501'; end if;
  select * into m from public.game_modes where id = r.mode_id;
  board := m.delivery = 'board_turns';

  if coalesce(array_length(picks, 1), 0) > public.room_pick_quota(r) then
    perform public.room_error('too_many_picks');
  end if;
  if exists (select 1 from unnest(picks) c
              where not exists (select 1 from public.question_categories qc
                                 where qc.id = c and qc.enabled and qc.group_id = any (r.group_ids))) then
    perform public.room_error('bad_category');
  end if;

  if board and r.teams_enabled then
    if me.team is null then perform public.room_error('choose_team_first'); end if;
    -- The first team member to pick becomes the team's leader.
    if not me.team_leader then
      if exists (select 1 from public.room_players where room_id = room and team = me.team
                  and team_leader and status = 'active') then
        perform public.room_error('leader_picks');
      end if;
      update public.room_players set team_leader = true where room_id = room and user_id = uid;
    end if;
  end if;
  -- On the board each category is one column, so it can be picked once.
  if board and exists (select 1 from public.room_category_picks
                        where room_id = room and user_id <> uid and category_id = any (picks)) then
    perform public.room_error('category_taken');
  end if;

  delete from public.room_category_picks where room_id = room and user_id = uid;
  insert into public.room_category_picks (room_id, user_id, category_id)
  select room, uid, c from unnest(picks) c;
end;
$$;
revoke execute on function public.pick_categories(uuid, uuid[]) from public, anon;

create or replace function public.set_ready(room uuid, ready boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  me public.room_players;
  board boolean;
  have int;
  active int;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  select * into me from public.room_players where room_id = room and user_id = uid and status = 'active';
  if not found then raise exception 'not a member' using errcode = '42501'; end if;

  if ready then
    select count(*) into active from public.room_players where room_id = room and status = 'active';
    if active < public.setting_int('room.min_players') then perform public.room_error('need_players'); end if;
    if r.teams_enabled and me.team is null then perform public.room_error('choose_team_first'); end if;
    board := (select delivery from public.game_modes where id = r.mode_id) = 'board_turns';
    if board and r.teams_enabled then
      -- Ready once the team's leader has picked the team's categories.
      select count(*) into have from public.room_category_picks k
        join public.room_players p on p.room_id = k.room_id and p.user_id = k.user_id
       where k.room_id = room and p.team = me.team and p.team_leader;
    else
      select count(*) into have from public.room_category_picks where room_id = room and user_id = uid;
    end if;
    if have < public.room_pick_quota(r) then perform public.room_error('pick_first'); end if;
  end if;

  update public.room_players set is_ready = ready where room_id = room and user_id = uid;
  if ready and r.ready_deadline is null then
    update public.rooms set ready_deadline =
      now() + make_interval(secs => public.setting_int('timer.ready_countdown_ms') / 1000.0)
     where id = room;
  end if;
  perform public.room_try_start(room);
end;
$$;
revoke execute on function public.set_ready(uuid, boolean) from public, anon;

-- Any member's phone calls this when its countdown ends; the server decides.
create or replace function public.advance_room(room uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  return public.room_try_start(room);
end;
$$;
revoke execute on function public.advance_room(uuid) from public, anon;

create or replace function public.touch_room(room uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.room_players set last_seen_at = now()
   where room_id = room and user_id = (select auth.uid()) and status = 'active'
$$;
revoke execute on function public.touch_room(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- Teams (host turns them on; players choose; host can move anyone)
-- ---------------------------------------------------------------------------
create or replace function public.set_teams(room uuid, enabled boolean, team_count int default 2)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  if r.host_id is distinct from uid then raise exception 'host only' using errcode = '42501'; end if;
  if not ((select creator_options from public.game_modes where id = r.mode_id) ? 'teams') then
    perform public.room_error('teams_not_allowed');
  end if;
  if enabled and (team_count < 2 or team_count > public.user_limit(uid, 'max_teams')) then
    perform public.room_error('bad_team_count');
  end if;
  update public.rooms set teams_enabled = enabled,
    team_count = case when enabled then set_teams.team_count else rooms.team_count end,
    ready_deadline = null, countdown_resets = 0
   where id = room;
  update public.room_players set team = null, team_leader = false, is_ready = false where room_id = room;
  -- Board picks belong to team leaders in team mode, to players otherwise.
  if (select delivery from public.game_modes where id = r.mode_id) = 'board_turns' then
    delete from public.room_category_picks where room_id = room;
  end if;
end;
$$;
revoke execute on function public.set_teams(uuid, boolean, int) from public, anon;

create or replace function public.place_in_team(room uuid, player uuid, team int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  if not r.teams_enabled then perform public.room_error('teams_off'); end if;
  if player <> uid and r.host_id is distinct from uid then
    raise exception 'host only' using errcode = '42501';
  end if;
  if team < 1 or team > r.team_count then perform public.room_error('bad_team'); end if;
  update public.room_players set team = place_in_team.team, team_leader = false, is_ready = false
   where room_id = room and user_id = player and status = 'active';
  if not found then perform public.room_error('not_in_room'); end if;
  delete from public.room_category_picks k using public.game_modes m
   where k.room_id = room and k.user_id = player and m.id = r.mode_id and m.delivery = 'board_turns';
end;
$$;
revoke execute on function public.place_in_team(uuid, uuid, int) from public, anon;

-- ---------------------------------------------------------------------------
-- Kick by vote
-- ---------------------------------------------------------------------------

-- Who may vote on kicking target: active players except the target; in
-- team mode only the target's team mates.
create or replace function public.kick_voters(room uuid, target uuid)
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select p.user_id from public.room_players p
  join public.rooms r on r.id = p.room_id
  where p.room_id = room and p.status = 'active' and p.user_id <> target
    and (not r.teams_enabled
         or p.team = (select t.team from public.room_players t where t.room_id = room and t.user_id = target))
$$;
revoke execute on function public.kick_voters(uuid, uuid) from public, anon, authenticated;

create or replace function public.kick_check(vote uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.kick_votes;
  eligible int;
  yes int;
begin
  select * into v from public.kick_votes where id = vote and result is null for update;
  if not found then return false; end if;
  select count(*) into eligible from public.kick_voters(v.room_id, v.target_id);
  select count(*) into yes from public.kick_ballots b
   where b.vote_id = vote and b.voter_id in (select public.kick_voters(v.room_id, v.target_id));
  if eligible = 0 or yes * 100 < public.setting_int('room.kick_vote_pct') * eligible then
    return false;
  end if;
  update public.kick_votes set result = 'kicked', resolved_at = now() where id = vote;
  update public.room_players set status = 'kicked', left_at = now(), is_ready = false, team_leader = false
   where room_id = v.room_id and user_id = v.target_id;
  insert into public.room_bans (room_id, user_id, reason) values (v.room_id, v.target_id, 'vote')
  on conflict do nothing;
  perform public.room_after_leave(v.room_id, v.target_id);
  return true;
end;
$$;
revoke execute on function public.kick_check(uuid) from public, anon, authenticated;

-- Starts (or joins) a vote to kick target with a yes vote. Returns the vote id.
create or replace function public.vote_kick(room uuid, target uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  vid uuid;
begin
  select * into r from public.rooms where id = room;
  if not found or r.status not in ('waiting', 'playing') then perform public.room_error('room_not_open'); end if;
  if target = uid then perform public.room_error('cannot_kick_self'); end if;
  if not exists (select 1 from public.room_players where room_id = room and user_id = target and status = 'active') then
    perform public.room_error('not_in_room');
  end if;
  if uid not in (select public.kick_voters(room, target)) then
    raise exception 'cannot vote on this player' using errcode = '42501';
  end if;
  if target = r.host_id and public.user_flag(target, 'kick_immune_creator') then
    perform public.room_error('host_immune');
  end if;

  select id into vid from public.kick_votes where room_id = room and target_id = target and result is null;
  if vid is null then
    insert into public.kick_votes (room_id, target_id, started_by) values (room, target, uid) returning id into vid;
  end if;
  -- A vote cannot be taken back: a second press changes nothing.
  insert into public.kick_ballots (vote_id, voter_id) values (vid, uid) on conflict do nothing;
  perform public.kick_check(vid);
  return vid;
end;
$$;
revoke execute on function public.vote_kick(uuid, uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- Reading: open rooms list and one room's full state
-- ---------------------------------------------------------------------------
create or replace function public.list_rooms(mode_key text)
returns table (id uuid, code text, host_name text, players int, max_players int,
               teams_enabled boolean, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id, r.code,
         (select p.display_name from public.room_players p where p.room_id = r.id and p.user_id = r.host_id),
         (select count(*)::int from public.room_players p where p.room_id = r.id and p.status = 'active'),
         r.max_players, r.teams_enabled, r.created_at
  from public.rooms r join public.game_modes m on m.id = r.mode_id
  where m.key = mode_key and r.status = 'waiting' and not r.is_private
    and (select auth.uid()) is not null
    and not exists (select 1 from public.room_bans b where b.room_id = r.id and b.user_id = (select auth.uid()))
    and exists (select 1 from public.room_players p where p.room_id = r.id and p.status = 'active')
  order by r.created_at desc
  limit public.setting_int('room.list_limit')
$$;
revoke execute on function public.list_rooms(text) from public, anon;

create or replace function public.room_state(room uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  m public.game_modes;
  me_status text;
begin
  select * into r from public.rooms where id = room;
  if not found then perform public.room_error('room_not_found'); end if;
  select status into me_status from public.room_players where room_id = room and user_id = uid;
  if me_status is null then raise exception 'not a member' using errcode = '42501'; end if;
  select * into m from public.game_modes where id = r.mode_id;

  return jsonb_build_object(
    'server_now', now(),
    'my_status', me_status,
    'room', to_jsonb(r) - 'created_by' - 'closed_by',
    'mode', jsonb_build_object('key', m.key, 'name', m.name, 'delivery', m.delivery,
                               'creator_options', m.creator_options),
    'pick_quota', public.room_pick_quota(r),
    'host_immune', r.host_id is not null and public.user_flag(r.host_id, 'kick_immune_creator'),
    'max_teams', case when r.host_id is null then 2 else public.user_limit(r.host_id, 'max_teams') end,
    'players', coalesce((select jsonb_agg(jsonb_build_object(
        'user_id', p.user_id, 'name', p.display_name, 'avatar_id', p.avatar_id, 'team', p.team,
        'team_leader', p.team_leader, 'ready', p.is_ready, 'joined_at', p.joined_at,
        'last_seen_at', p.last_seen_at) order by p.joined_at)
      from public.room_players p where p.room_id = room and p.status = 'active'), '[]'),
    'picks', coalesce((select jsonb_agg(jsonb_build_object('user_id', k.user_id, 'category_id', k.category_id))
      from public.room_category_picks k where k.room_id = room), '[]'),
    'votes', coalesce((select jsonb_agg(jsonb_build_object(
        'id', v.id, 'target_id', v.target_id,
        'yes', (select count(*) from public.kick_ballots b where b.vote_id = v.id),
        'eligible', (select count(*) from public.kick_voters(room, v.target_id)),
        'i_voted', exists (select 1 from public.kick_ballots b where b.vote_id = v.id and b.voter_id = uid),
        'i_can_vote', uid in (select public.kick_voters(room, v.target_id))))
      from public.kick_votes v where v.room_id = room and v.result is null), '[]')
  );
end;
$$;
revoke execute on function public.room_state(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- Row-level security: members read their room; nobody writes directly.
-- ---------------------------------------------------------------------------
alter table public.rooms               enable row level security;
alter table public.room_players        enable row level security;
alter table public.room_category_picks enable row level security;
alter table public.kick_votes          enable row level security;
alter table public.kick_ballots        enable row level security;
alter table public.room_bans           enable row level security;

create policy rooms_select on public.rooms for select to authenticated
  using (public.room_member(id) or public.has_permission('rooms.moderate'));
create policy room_players_select on public.room_players for select to authenticated
  using (public.room_member(room_id) or public.has_permission('rooms.moderate'));
create policy room_category_picks_select on public.room_category_picks for select to authenticated
  using (public.room_member(room_id));
create policy kick_votes_select on public.kick_votes for select to authenticated
  using (public.room_member(room_id) or public.has_permission('rooms.moderate'));
create policy kick_ballots_select on public.kick_ballots for select to authenticated
  using (exists (select 1 from public.kick_votes v where v.id = vote_id and public.room_member(v.room_id)));
create policy room_bans_select on public.room_bans for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('rooms.moderate'));

-- ---------------------------------------------------------------------------
-- Realtime: a private channel per room ("room:<id>"). Any change sends a
-- small "changed" signal; members then re-read room_state. Presence on the
-- same channel shows who is away.
-- ---------------------------------------------------------------------------
create or replace function public.room_topic_member()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select realtime.topic()) like 'room:%'
     and public.room_member(nullif(substr((select realtime.topic()), 6), '')::uuid)
$$;

create policy room_channel_read on realtime.messages for select to authenticated
  using (public.room_topic_member());
create policy room_channel_presence on realtime.messages for insert to authenticated
  with check (realtime.messages.extension = 'presence' and public.room_topic_member());

create or replace function public.room_signal()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  rid uuid;
begin
  rid := case tg_table_name
    when 'rooms' then coalesce(new.id, old.id)
    when 'kick_ballots' then (select room_id from public.kick_votes
                               where id = coalesce(new.vote_id, old.vote_id))
    else coalesce(new.room_id, old.room_id)
  end;
  if rid is not null then
    perform realtime.send(jsonb_build_object('table', tg_table_name), 'changed', 'room:' || rid, true);
  end if;
  return null;
end;
$$;
revoke execute on function public.room_signal() from public, anon, authenticated;

create trigger room_signal after insert or update or delete on public.rooms
  for each row execute function public.room_signal();
create trigger room_signal after insert or update or delete on public.room_players
  for each row execute function public.room_signal();
create trigger room_signal after insert or update or delete on public.room_category_picks
  for each row execute function public.room_signal();
create trigger room_signal after insert or update or delete on public.kick_votes
  for each row execute function public.room_signal();
create trigger room_signal after insert or update or delete on public.kick_ballots
  for each row execute function public.room_signal();

-- ---------------------------------------------------------------------------
-- Server tick: absence, countdowns that ran out, empty rooms.
-- ---------------------------------------------------------------------------
create or replace function public.rooms_tick()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  p record;
  r record;
begin
  for p in select room_id, user_id from public.room_players
            where status = 'active'
              and last_seen_at < now() - make_interval(secs => public.setting_int('timer.absence_kick_ms') / 1000.0) loop
    update public.room_players set status = 'left', left_at = now(), is_ready = false, team_leader = false
     where room_id = p.room_id and user_id = p.user_id;
    perform public.room_after_leave(p.room_id, p.user_id);
  end loop;

  for r in select id from public.rooms
            where status = 'waiting' and ready_deadline is not null and ready_deadline <= now() loop
    perform public.room_try_start(r.id);
  end loop;

  update public.rooms rm set status = 'closed', finished_at = now()
   where rm.status = 'waiting'
     and rm.created_at < now() - make_interval(secs => public.setting_int('room.empty_close_ms') / 1000.0)
     and not exists (select 1 from public.room_players p where p.room_id = rm.id and p.status = 'active');
end;
$$;
revoke execute on function public.rooms_tick() from public, anon, authenticated;

select cron.schedule('rooms-tick', '30 seconds', 'select public.rooms_tick()');
