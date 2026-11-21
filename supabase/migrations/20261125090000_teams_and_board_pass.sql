-- Step 23, batch B2: teams and the board's pass rule.
--
-- * Board: a wrong answer or no answer passes the question to the other side
--   only with exactly two teams (mode param board_pass_two_teams_only, on by
--   default). Solo, or three teams or more: the question does not pass and
--   the cell is used with no points.
-- * A mode can start with teams on (params teams_default, teams_default_count);
--   the board does, with two teams.
-- * Team names: the team's leader (or the host) may name the team; optional.
-- * The host may make any team member its leader.
-- * Joining teams: «free» (players pick, the host may move anyone) or
--   «random» (the host shuffles; players cannot move themselves).
-- * Teams are filled evenly: a joining player goes to the smallest team, and
--   turning teams on or changing their number spreads everyone evenly.
-- * A team cannot take more than ceil(max_players / team_count) players.

alter table public.rooms
  add column team_names jsonb not null default '{}'::jsonb check (jsonb_typeof(team_names) = 'object'),
  add column team_join  text  not null default 'free' check (team_join in ('free', 'random'));

update public.game_modes
   set params = params || '{"board_pass_two_teams_only": true, "teams_default": true, "teams_default_count": 2}'::jsonb
 where key = 'board';
update public.game_modes
   set params = params || '{"teams_default": false, "teams_default_count": 2}'::jsonb
 where key in ('quick', 'top_ten');

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('room.team_name_max', '16', 'int', 'rooms', '{"ar": "أقصى طول لاسم الفريق"}', true)
on conflict (key) do nothing;

insert into public.ui_texts (key, locale, value) values
  ('room.error.not_leader', 'ar', 'قائد الفريق أو صاحب الغرفة فقط'),
  ('room.error.bad_team_name', 'ar', 'اسم الفريق غير مناسب'),
  ('room.error.teams_random', 'ar', 'التوزيع عشوائي: صاحب الغرفة يوزّع الفرق'),
  ('room.error.team_full', 'ar', 'هذا الفريق مكتمل'),
  ('room.error.not_in_team', 'ar', 'هذا اللاعب ليس في فريق')
on conflict (key, locale) do nothing;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- Does a wrong or missing answer pass the question to the next side?
create or replace function public.room_question_passes(r public.rooms)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when coalesce((m.params ->> 'board_pass_two_teams_only')::boolean, true)
      then r.teams_enabled and r.team_count = 2
    else true
  end
  from public.game_modes m where m.id = r.mode_id
$$;
revoke execute on function public.room_question_passes(public.rooms) from public, anon, authenticated;

-- Most players one team may hold.
create or replace function public.room_team_capacity(r public.rooms)
returns int
language sql
immutable
set search_path = ''
as $$
  select greatest(1, ceil(r.max_players::numeric / greatest(r.team_count, 2))::int)
$$;
revoke execute on function public.room_team_capacity(public.rooms) from public, anon, authenticated;

-- Spreads the active players evenly over the teams (random order, or by
-- join order) and clears leaders, ready flags and board picks.
create or replace function public.room_spread_teams(room uuid, shuffled boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
begin
  select * into r from public.rooms where id = room;
  with ord as (
    select p.user_id,
           row_number() over (order by case when shuffled then random() end, p.joined_at) - 1 as k
      from public.room_players p
     where p.room_id = room and p.status = 'active'
  )
  update public.room_players p
     set team = 1 + (ord.k % r.team_count)::int, team_leader = false, is_ready = false
    from ord
   where p.room_id = room and p.user_id = ord.user_id;
  update public.rooms set ready_deadline = null where id = room;
  delete from public.room_category_picks k using public.game_modes m
   where k.room_id = room and m.id = r.mode_id and m.delivery = 'board_turns';
end;
$$;
revoke execute on function public.room_spread_teams(uuid, boolean) from public, anon, authenticated;

-- A player who joins (or comes back) while teams are on goes to the smallest
-- team that still has room.
create or replace function public.room_players_auto_team()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
begin
  if new.status <> 'active' or new.team is not null then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'active' then return new; end if;
  select * into r from public.rooms where id = new.room_id;
  if not found or not r.teams_enabled or r.status <> 'waiting' then return new; end if;
  select t into new.team
    from generate_series(1, r.team_count) t
   order by (select count(*) from public.room_players p
              where p.room_id = new.room_id and p.status = 'active' and p.team = t
                and p.user_id <> new.user_id), t
   limit 1;
  return new;
end;
$$;
revoke execute on function public.room_players_auto_team() from public, anon, authenticated;

create trigger room_players_auto_team before insert or update of status, team on public.room_players
  for each row execute function public.room_players_auto_team();

-- ---------------------------------------------------------------------------
-- Board: who may receive a passed question (was: always the next side)
-- ---------------------------------------------------------------------------
create or replace function public.game_board_open(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  live text[];
  n int;
  t int;
  transfers int;
  sides text[];
begin
  select * into r from public.rooms where id = room;
  live := array(select x from unnest(r.board_order) with ordinality as o(x, i)
                 where public.game_side_active(room, x) order by i);
  n := coalesce(array_length(live, 1), 0);
  if n = 0 or not exists (select 1 from public.room_board where room_id = room and state = 'open') then
    perform public.game_finish(room);
    return;
  end if;
  t := r.board_turn;  -- turns taken so far
  transfers := case
    when public.room_question_passes(r) then
      least(n - 1, coalesce((select (params ->> 'board_transfers')::int from public.game_modes
                              where id = r.mode_id), 1))
    else 0  -- solo or three teams and more: the question stays with this side
  end;
  sides := array(select live[1 + ((t + i) % n)] from generate_series(0, transfers) i);

  update public.rooms set round = round + 1, board_turn = board_turn + 1 where id = room;
  insert into public.room_rounds (room_id, round, sides, turn)
  values (room, r.round + 1, sides, 1);
  perform public.game_set_phase(room, 'board', public.setting_int('timer.board_pick_ms'));
end;
$$;
revoke execute on function public.game_board_open(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Room creation: teams on by default where the mode says so
-- ---------------------------------------------------------------------------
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
  teams_on boolean;
  tcount int;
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

  -- Teams by default (e.g. the board starts with two teams).
  tcount := least(greatest(coalesce((m.params ->> 'teams_default_count')::int, 2), 2),
                  public.user_limit(uid, 'max_teams'));
  teams_on := opts ? 'teams' and coalesce((m.params ->> 'teams_default')::boolean, false) and tcount >= 2;

  code := public.gen_room_code();
  insert into public.rooms (code, mode_id, host_id, created_by, is_private, group_ids, question_time_ms,
                            rounds, category_count, max_players, lifelines, teams_enabled, team_count)
  values (code, m.id, uid, uid, opts ? 'private' and coalesce((settings ->> 'is_private')::boolean, false),
          groups, qtime, rounds, cats, players, lifelines, teams_on, case when teams_on then tcount else 2 end);
  return code;
end;
$$;
revoke execute on function public.create_room(text, jsonb) from public, anon;

-- ---------------------------------------------------------------------------
-- Teams on/off and their number: everyone is spread evenly again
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
    team_names = '{}'::jsonb,
    ready_deadline = null, countdown_resets = 0
   where id = room;
  update public.room_players set team = null, team_leader = false, is_ready = false where room_id = room;
  -- Board picks belong to team leaders in team mode, to players otherwise.
  if (select delivery from public.game_modes where id = r.mode_id) = 'board_turns' then
    delete from public.room_category_picks where room_id = room;
  end if;
  if enabled then
    perform public.room_spread_teams(room, r.team_join = 'random');
  end if;
end;
$$;
revoke execute on function public.set_teams(uuid, boolean, int) from public, anon;

-- A player moves to a team (free joining), or the host places anyone.
create or replace function public.place_in_team(room uuid, player uuid, team int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  is_host boolean;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  if not r.teams_enabled then perform public.room_error('teams_off'); end if;
  is_host := r.host_id is not distinct from uid;
  if player <> uid and not is_host then
    raise exception 'host only' using errcode = '42501';
  end if;
  if r.team_join = 'random' and not is_host then perform public.room_error('teams_random'); end if;
  if team < 1 or team > r.team_count then perform public.room_error('bad_team'); end if;
  if (select count(*) from public.room_players p
       where p.room_id = room and p.status = 'active' and p.team = place_in_team.team
         and p.user_id <> player) >= public.room_team_capacity(r) then
    perform public.room_error('team_full');
  end if;
  update public.room_players set team = place_in_team.team, team_leader = false, is_ready = false
   where room_id = room and user_id = player and status = 'active';
  if not found then perform public.room_error('not_in_room'); end if;
  delete from public.room_category_picks k using public.game_modes m
   where k.room_id = room and k.user_id = player and m.id = r.mode_id and m.delivery = 'board_turns';
end;
$$;
revoke execute on function public.place_in_team(uuid, uuid, int) from public, anon;

-- The host shuffles everyone into random, even teams.
create or replace function public.shuffle_teams(room uuid)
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
  if not r.teams_enabled then perform public.room_error('teams_off'); end if;
  perform public.room_spread_teams(room, true);
end;
$$;
revoke execute on function public.shuffle_teams(uuid) from public, anon;

-- The host chooses how players join teams; «random» shuffles at once.
create or replace function public.set_team_join(room uuid, join_mode text)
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
  if join_mode not in ('free', 'random') then perform public.room_error('bad_team_join'); end if;
  update public.rooms set team_join = join_mode where id = room;
  if join_mode = 'random' and r.teams_enabled then
    perform public.room_spread_teams(room, true);
  end if;
end;
$$;
revoke execute on function public.set_team_join(uuid, text) from public, anon;

-- The host (or the team's current leader) hands the lead to a team member.
create or replace function public.set_team_leader(room uuid, player uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  tm int;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  if not r.teams_enabled then perform public.room_error('teams_off'); end if;
  select p.team into tm from public.room_players p
   where p.room_id = room and p.user_id = player and p.status = 'active';
  if tm is null then perform public.room_error('not_in_team'); end if;
  if r.host_id is distinct from uid and public.game_team_leader(room, tm) is distinct from uid then
    perform public.room_error('not_leader');
  end if;
  update public.room_players set team_leader = (user_id = player)
   where room_id = room and team = tm and status = 'active';
  -- On the board the leader picks the team's categories: start them again.
  delete from public.room_category_picks k using public.room_players p, public.game_modes m
   where k.room_id = room and p.room_id = room and p.user_id = k.user_id and p.team = tm
     and m.id = r.mode_id and m.delivery = 'board_turns';
end;
$$;
revoke execute on function public.set_team_leader(uuid, uuid) from public, anon;

-- The team's leader (or the host) names the team; an empty name clears it.
create or replace function public.set_team_name(room uuid, team int, team_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  n text;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  if not r.teams_enabled then perform public.room_error('teams_off'); end if;
  if team < 1 or team > r.team_count then perform public.room_error('bad_team'); end if;
  if r.host_id is distinct from uid and public.game_team_leader(room, team) is distinct from uid then
    perform public.room_error('not_leader');
  end if;
  n := regexp_replace(btrim(coalesce(team_name, '')), '\s+', ' ', 'g');
  if char_length(n) > public.setting_int('room.team_name_max') then
    perform public.room_error('bad_team_name');
  end if;
  if n <> '' and exists (select 1 from public.banned_words w
                          where ' ' || public.normalize_ar(n) || ' ' like '% ' || w.normalized || ' %') then
    perform public.room_error('bad_team_name');
  end if;
  update public.rooms
     set team_names = case when n = '' then team_names - team::text
                           else team_names || jsonb_build_object(team::text, n) end
   where id = room;
end;
$$;
revoke execute on function public.set_team_name(uuid, int, text) from public, anon;

-- ---------------------------------------------------------------------------
-- Room state: + whether the question passes, and the team capacity
-- ---------------------------------------------------------------------------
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
    'question_passes', m.delivery = 'board_turns' and public.room_question_passes(r),
    'team_capacity', public.room_team_capacity(r),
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
