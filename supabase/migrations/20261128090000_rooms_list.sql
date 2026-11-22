-- Step 23, A2: the rooms page as designed.
-- * Rooms get an optional name (checked for length and banned words).
-- * The list shows private rooms (badge, no code: join by code or link only)
--   and rooms already playing (at the bottom, with the round), plus what a
--   room card shows: name, host's gold, host's bot, groups, rounds/time.
-- * «دخول سريع»: join the newest open public room of a mode at once.

alter table public.rooms add column name text check (char_length(name) <= 60);

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('room.name_max', '24', 'int', 'rooms', '{"ar": "أطول اسم للغرفة (حروف)"}', true)
on conflict (key) do nothing;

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
  lkeys text[];
  luses int;
  teams_on boolean;
  tcount int;
  code text;
  rname text;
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
  if lifelines then
    -- Which of the mode's lifelines this room offers (none given = all).
    if jsonb_typeof(settings -> 'lifeline_keys') = 'array' then
      lkeys := array(select distinct jsonb_array_elements_text(settings -> 'lifeline_keys'));
      if coalesce(array_length(lkeys, 1), 0) = 0
         or exists (select 1 from unnest(lkeys) k
                     where not exists (select 1 from public.mode_components c
                                        join public.lifelines l on l.key = c.component_key and l.enabled
                                       where c.mode_id = m.id and c.component_kind = 'lifeline'
                                         and c.component_key = k and c.enabled)) then
        perform public.room_error('bad_lifelines');
      end if;
    end if;
    luses := coalesce((settings ->> 'lifeline_uses')::int, public.setting_int('room.lifeline_uses_default'));
    if luses < 1 or luses > public.setting_int('room.lifeline_uses_max') then
      perform public.room_error('bad_lifeline_uses');
    end if;
  end if;

  -- Teams by default (e.g. the board starts with two teams).
  tcount := least(greatest(coalesce((m.params ->> 'teams_default_count')::int, 2), 2),
                  public.user_limit(uid, 'max_teams'));
  teams_on := opts ? 'teams' and coalesce((m.params ->> 'teams_default')::boolean, false) and tcount >= 2;

  -- Optional room name (empty = «غرفة <host>» in the app).
  rname := nullif(regexp_replace(btrim(coalesce(settings ->> 'name', '')), '\s+', ' ', 'g'), '');
  if rname is not null and (char_length(rname) > public.setting_int('room.name_max')
      or exists (select 1 from public.banned_words w
                  where ' ' || public.normalize_ar(rname) || ' ' like '% ' || w.normalized || ' %')) then
    perform public.room_error('bad_room_name');
  end if;

  code := public.gen_room_code();
  insert into public.rooms (name, code, mode_id, host_id, created_by, is_private, group_ids, question_time_ms,
                            rounds, category_count, max_players, lifelines, lifeline_keys, lifeline_uses,
                            teams_enabled, team_count)
  values (rname, code, m.id, uid, uid, opts ? 'private' and coalesce((settings ->> 'is_private')::boolean, false),
          groups, qtime, rounds, cats, players, lifelines, lkeys, luses,
          teams_on, case when teams_on then tcount else 2 end);
  return code;
end;
$$;
revoke execute on function public.create_room(text, jsonb) from public, anon;

-- The paid (top-ranked) tier, e.g. gold.
create or replace function public.user_is_top_tier(uid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select uid is not null and public.user_tier_rank(uid) > 0
     and public.user_tier_rank(uid) >= (select max(t.rank) from public.tiers t)
$$;
revoke execute on function public.user_is_top_tier(uuid) from public, anon, authenticated;

drop function public.list_rooms(text);
create function public.list_rooms(mode_key text)
returns table (id uuid, code text, name text, host_name text, host_gold boolean, host_bot jsonb,
               players int, max_players int, teams_enabled boolean, is_private boolean,
               status text, round int, total_rounds int, rounds int, category_count int,
               question_time_ms int, group_names jsonb, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id,
         -- A private room's code is never listed: it is joined by code or link.
         case when r.is_private or r.status <> 'waiting' then null else r.code end,
         r.name,
         (select p.display_name from public.room_players p where p.room_id = r.id and p.user_id = r.host_id),
         public.user_is_top_tier(r.host_id),
         (select pr.bot from public.profiles pr where pr.id = r.host_id),
         (select count(*)::int from public.room_players p where p.room_id = r.id and p.status = 'active'),
         r.max_players, r.teams_enabled, r.is_private, r.status, r.round, r.total_rounds,
         r.rounds, r.category_count, r.question_time_ms,
         coalesce((select jsonb_agg(g.name order by g.sort) from public.question_groups g
                    where g.id = any (r.group_ids)), '[]'),
         r.created_at
  from public.rooms r join public.game_modes m on m.id = r.mode_id
  where m.key = mode_key and r.status in ('waiting', 'playing')
    and (select auth.uid()) is not null
    and not exists (select 1 from public.room_bans b where b.room_id = r.id and b.user_id = (select auth.uid()))
    and exists (select 1 from public.room_players p where p.room_id = r.id and p.status = 'active')
  order by (r.status = 'waiting') desc, r.created_at desc
  limit public.setting_int('room.list_limit')
$$;
revoke execute on function public.list_rooms(text) from public, anon;

create index if not exists rooms_mode_status_idx on public.rooms (mode_id, status, created_at desc)
  where status in ('waiting', 'playing');

-- «دخول سريع»: the code of the newest open public room with a free seat.
create or replace function public.quick_join_code(mode_key text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  found_code text;
begin
  select r.code into found_code
    from public.rooms r join public.game_modes m on m.id = r.mode_id
   where m.key = mode_key and m.enabled and r.status = 'waiting' and not r.is_private
     and not exists (select 1 from public.room_bans b where b.room_id = r.id and b.user_id = uid)
     and not exists (select 1 from public.room_players p
                      where p.room_id = r.id and p.user_id = uid and p.status = 'active')
     and (select count(*) from public.room_players p where p.room_id = r.id and p.status = 'active')
         between 1 and r.max_players - 1
   order by r.created_at desc
   limit 1;
  if found_code is null then perform public.room_error('no_rooms'); end if;
  return found_code;
end;
$$;
revoke execute on function public.quick_join_code(text) from public, anon;
