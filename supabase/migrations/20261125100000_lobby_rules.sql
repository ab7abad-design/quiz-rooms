-- Step 23, batch B1: waiting-room rules, per game mode (mode params, edited
-- in the dashboard).
--
-- * Start countdown: runs once lobby_start_min_ready players are ready (in
--   team play: once every team in use has a ready player), lasts
--   lobby_countdown_ms, stops when that is no longer true, and a newcomer
--   restarts it (lobby_reset_on_join, at most lobby_max_resets times).
--   Everyone ready still starts at once.
-- * Kick: before the start the host kicks directly; after the start only by
--   vote (as before).
-- * «Start now» for the host where lobby_early_start is on.
-- * Categories each player picks (quick question, top ten):
--   lobby_category_limit, default 1. The board keeps its own share rule.

update public.game_modes
   set params = params || '{"lobby_start_min_ready": 2, "lobby_countdown_ms": 30000, "lobby_reset_on_join": true,
                            "lobby_max_resets": 3, "lobby_early_start": true, "lobby_category_limit": 1}'::jsonb
 where key in ('quick', 'top_ten', 'board');

alter table public.room_bans drop constraint if exists room_bans_reason_check;
alter table public.room_bans add constraint room_bans_reason_check check (reason in ('vote', 'moderator', 'host'));

insert into public.ui_texts (key, locale, value) values
  ('room.error.kick_by_vote', 'ar', 'بعد بدء اللعبة يكون الطرد بالتصويت'),
  ('room.error.kick_by_host', 'ar', 'قبل البدء يطرد صاحب الغرفة فقط'),
  ('room.error.early_start_off', 'ar', 'البدء المبكر غير متاح في هذا النمط'),
  ('room.error.teams_unbalanced', 'ar', 'كل فريق يحتاج لاعباً واحداً على الأقل'),
  ('room.kicked_by_host', 'ar', 'أخرجك صاحب الغرفة.')
on conflict (key, locale) do nothing;

-- ---------------------------------------------------------------------------
-- Mode params with defaults
-- ---------------------------------------------------------------------------
create or replace function public.room_lobby_int(r public.rooms, param text, fallback int)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((m.params ->> param)::int, fallback) from public.game_modes m where m.id = r.mode_id
$$;
revoke execute on function public.room_lobby_int(public.rooms, text, int) from public, anon, authenticated;

create or replace function public.room_lobby_flag(r public.rooms, param text, fallback boolean)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((m.params ->> param)::boolean, fallback) from public.game_modes m where m.id = r.mode_id
$$;
revoke execute on function public.room_lobby_flag(public.rooms, text, boolean) from public, anon, authenticated;

create or replace function public.room_countdown_ms(r public.rooms)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select public.room_lobby_int(r, 'lobby_countdown_ms', public.setting_int('timer.ready_countdown_ms'))
$$;
revoke execute on function public.room_countdown_ms(public.rooms) from public, anon, authenticated;

-- Categories each player picks: the board shares its categories between
-- sides; the other modes use the mode's limit.
create or replace function public.room_pick_quota(r public.rooms)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when m.delivery <> 'board_turns' then greatest(1, public.room_lobby_int(r, 'lobby_category_limit', 1))
    when r.teams_enabled then greatest(1, coalesce(r.category_count, 0) / r.team_count)
    else greatest(1, coalesce(r.category_count, 0) /
      greatest(1, (select count(*) from public.room_players p where p.room_id = r.id and p.status = 'active'))::int)
  end
  from public.game_modes m where m.id = r.mode_id
$$;
revoke execute on function public.room_pick_quota(public.rooms) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Starting: everyone ready, or the countdown ran out
-- ---------------------------------------------------------------------------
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
  teams_ready int;
  due boolean;
begin
  select * into r from public.rooms where id = room for update;
  if r.status <> 'waiting' then return false; end if;
  select count(*), count(*) filter (where is_ready), count(*) filter (where team is null),
         count(distinct team), count(distinct team) filter (where is_ready)
    into active, ready, unteamed, teams_used, teams_ready
    from public.room_players where room_id = room and status = 'active';

  if active < public.setting_int('room.min_players')
     or (r.teams_enabled and (unteamed > 0 or teams_used < 2)) then
    -- Not startable: the countdown stops until it can run again.
    if r.ready_deadline is not null then
      update public.rooms set ready_deadline = null where id = room;
    end if;
    return false;
  end if;

  if ready = active then
    update public.rooms set status = 'playing', started_at = now(), ready_deadline = null where id = room;
    return true;
  end if;

  -- Does the countdown run? Solo: enough players ready. Teams: a ready
  -- player in every team in use.
  due := case when r.teams_enabled then teams_ready >= teams_used
              else ready >= public.room_lobby_int(r, 'lobby_start_min_ready', 2) end;
  if not due then
    if r.ready_deadline is not null then
      update public.rooms set ready_deadline = null where id = room;
    end if;
    return false;
  end if;
  if r.ready_deadline is null then
    update public.rooms
       set ready_deadline = now() + make_interval(secs => public.room_countdown_ms(r) / 1000.0)
     where id = room;
    return false;
  end if;
  if r.ready_deadline <= now() then
    update public.rooms set status = 'playing', started_at = now(), ready_deadline = null where id = room;
    return true;
  end if;
  return false;
end;
$$;
revoke execute on function public.room_try_start(uuid) from public, anon, authenticated;

-- set_ready no longer starts the countdown itself: room_try_start decides.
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
  perform public.room_try_start(room);
end;
$$;
revoke execute on function public.set_ready(uuid, boolean) from public, anon;

-- A newcomer restarts a running countdown (per-mode switch and limit).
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

  if not was_member and r.ready_deadline is not null
     and public.room_lobby_flag(r, 'lobby_reset_on_join', true)
     and r.countdown_resets < public.room_lobby_int(r, 'lobby_max_resets',
                                                    public.setting_int('timer.ready_countdown_resets')) then
    update public.rooms set
      ready_deadline = now() + make_interval(secs => public.room_countdown_ms(r) / 1000.0),
      countdown_resets = countdown_resets + 1
    where id = r.id;
  end if;
  return r.id;
end;
$$;
revoke execute on function public.join_room(text, text, uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- Kick: the host before the start, a vote after it
-- ---------------------------------------------------------------------------
create or replace function public.host_kick(room uuid, target uuid)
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
  if not found or r.status not in ('waiting', 'playing') then perform public.room_error('room_not_open'); end if;
  if r.host_id is distinct from uid then raise exception 'host only' using errcode = '42501'; end if;
  if r.status <> 'waiting' then perform public.room_error('kick_by_vote'); end if;
  if target = uid then perform public.room_error('cannot_kick_self'); end if;
  update public.room_players set status = 'kicked', left_at = now(), is_ready = false, team_leader = false
   where room_id = room and user_id = target and status = 'active';
  if not found then perform public.room_error('not_in_room'); end if;
  insert into public.room_bans (room_id, user_id, reason) values (room, target, 'host')
  on conflict do nothing;
  perform public.room_after_leave(room, target);
  perform public.room_try_start(room);  -- the countdown may stop or the rest may all be ready
end;
$$;
revoke execute on function public.host_kick(uuid, uuid) from public, anon;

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
  if r.status = 'waiting' then perform public.room_error('kick_by_host'); end if;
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
-- «Start now» (host), where the mode allows it
-- ---------------------------------------------------------------------------
create or replace function public.start_now(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  active int;
  unteamed int;
  teams_used int;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'waiting' then perform public.room_error('room_not_waiting'); end if;
  if r.host_id is distinct from uid then raise exception 'host only' using errcode = '42501'; end if;
  if not public.room_lobby_flag(r, 'lobby_early_start', true) then perform public.room_error('early_start_off'); end if;
  select count(*), count(*) filter (where team is null), count(distinct team)
    into active, unteamed, teams_used
    from public.room_players where room_id = room and status = 'active';
  if active < public.setting_int('room.min_players') then perform public.room_error('need_players'); end if;
  if r.teams_enabled and (unteamed > 0 or teams_used < 2) then perform public.room_error('teams_unbalanced'); end if;
  update public.rooms set status = 'playing', started_at = now(), ready_deadline = null where id = room;
end;
$$;
revoke execute on function public.start_now(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- Room state: + the lobby rules the app shows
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
    'lobby', jsonb_build_object(
      'start_min_ready', public.room_lobby_int(r, 'lobby_start_min_ready', 2),
      'countdown_ms', public.room_countdown_ms(r),
      'early_start', public.room_lobby_flag(r, 'lobby_early_start', true)),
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
