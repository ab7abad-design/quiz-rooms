-- «حسب النمط» (owner, after the step 23 review): the «توب تن» mode becomes a
-- mode where the room's creator picks ONE question format (top ten, order,
-- multiple choice, typed, bluff, or any format the dashboard enables for the
-- mode) and every round uses it. No add-on rules; lifelines and teams as in
-- the quick mode, all switchable from the dashboard.
-- * The mode keeps its row (rooms, settings, top-ten numbers stay) under the
--   new key by_format, so it no longer shares a name with the top-ten format.
-- * rooms.format_key holds the creator's choice; old top-ten rooms get
--   'top_ten'.
-- * Every format and the quick mode's lifelines are enabled for the mode, and
--   every question of the shared bank is linked to it.
-- * create_room checks the format; a round draws only it; the waiting room
--   lists only categories with questions of it; the rooms list says it.

update public.game_modes
   set key = 'by_format',
       name = '{"ar": "حسب النمط"}',
       description = '{"ar": "اختر شكلاً واحداً للأسئلة عند إنشاء الغرفة، مثل توب تن أو رتّب العناصر أو الخيارات المتعددة، وتأتي كل الجولات به."}',
       creator_options = '["categories", "format", "question_time", "rounds", "max_players", "lifelines", "private", "teams"]'
 where key = 'top_ten';

alter table public.rooms add column format_key text references public.question_formats (key);
comment on column public.rooms.format_key is 'The one question format of every round («حسب النمط»); null = the mode draws.';

update public.rooms r set format_key = 'top_ten'
  from public.game_modes m
 where m.id = r.mode_id and m.key = 'by_format' and r.format_key is null;

-- Every enabled format, weight 1.
insert into public.mode_components (mode_id, component_kind, component_key, enabled, draw_weight)
select m.id, 'format', f.key, true, 1
  from public.game_modes m, public.question_formats f
 where m.key = 'by_format' and f.enabled
on conflict do nothing;

-- The quick mode's lifelines.
insert into public.mode_components (mode_id, component_kind, component_key, enabled, draw_weight)
select m.id, c.component_kind, c.component_key, c.enabled, c.draw_weight
  from public.game_modes m, public.mode_components c
 where m.key = 'by_format' and c.component_kind = 'lifeline'
   and c.mode_id = (select id from public.game_modes where key = 'quick')
on conflict do nothing;

-- No add-ons ("no extra rules").
update public.mode_components c set enabled = false
  from public.game_modes m
 where m.id = c.mode_id and m.key = 'by_format' and c.component_kind = 'addon';

-- The shared bank's questions, in every format the mode plays.
insert into public.question_modes (question_id, mode_id)
select q.id, m.id
  from public.questions q
  join public.question_categories qc on qc.id = q.category_id
  join public.question_groups g on g.id = qc.group_id and g.mode_id is null
  cross join public.game_modes m
 where m.key = 'by_format'
   and exists (select 1 from public.mode_components c
                where c.mode_id = m.id and c.component_kind = 'format'
                  and c.component_key = q.format_key and c.enabled)
on conflict do nothing;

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
  fkey text;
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

  -- Solo or teams: the creator chooses on the create page (where the mode
  -- allows it); otherwise the mode's default (the board starts with two).
  if opts ? 'teams' and settings ? 'teams' then
    teams_on := coalesce((settings ->> 'teams')::boolean, false);
    tcount := coalesce((settings ->> 'team_count')::int,
                       (m.params ->> 'teams_default_count')::int, 2);
    if teams_on and (tcount < 2 or tcount > least(public.user_limit(uid, 'max_teams'), players)) then
      perform public.room_error('bad_team_count');
    end if;
  else
    tcount := least(greatest(coalesce((m.params ->> 'teams_default_count')::int, 2), 2),
                    public.user_limit(uid, 'max_teams'));
    teams_on := opts ? 'teams' and coalesce((m.params ->> 'teams_default')::boolean, false) and tcount >= 2;
  end if;

  -- One question format for every round («حسب النمط»): one of the mode's
  -- enabled formats.
  if opts ? 'format' then
    fkey := nullif(settings ->> 'format_key', '');
    if fkey is null or not exists (
         select 1 from public.mode_components c
           join public.question_formats f on f.key = c.component_key and f.enabled
          where c.mode_id = m.id and c.component_kind = 'format' and c.enabled
            and c.draw_weight > 0 and c.component_key = fkey) then
      perform public.room_error('bad_format');
    end if;
  end if;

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
                            teams_enabled, team_count, format_key)
  values (rname, code, m.id, uid, uid, opts ? 'private' and coalesce((settings ->> 'is_private')::boolean, false),
          groups, qtime, rounds, cats, players, lifelines, lkeys, luses,
          teams_on, case when teams_on then tcount else 2 end, fkey);
  return code;
end;
$$;
revoke execute on function public.create_room(text, jsonb) from public, anon;
grant execute on function public.create_room(text, jsonb) to authenticated;

create or replace function public.game_draw_round(room uuid, rnd int)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  cat uuid;
  fmt text;
  sc text;
  adds text[];
  need_media boolean;
  q uuid;
begin
  select * into r from public.rooms where id = room;
  select category_id into cat from public.room_rounds where room_id = room and round = rnd;

  -- The planned category may have run out: fall back to any other one.
  if cat is null or not exists (select 1 from public.game_question_pool(room, cat, r.format_key, false)) then
    select qc.id into cat from public.question_categories qc
     where qc.group_id = any (r.group_ids) and qc.enabled
       and exists (select 1 from public.game_question_pool(room, qc.id, r.format_key, false))
     order by random() limit 1;
    if cat is null then return false; end if;
  end if;

  -- Format: weighted among the mode's enabled formats that still have questions here.
  select f.key into fmt
    from public.mode_components c
    join public.question_formats f on f.key = c.component_key and f.enabled
   where c.mode_id = r.mode_id and c.component_kind = 'format' and c.enabled and c.draw_weight > 0
     and (r.format_key is null or f.key = r.format_key)
     and exists (select 1 from public.game_question_pool(room, cat, f.key, false))
   order by -ln(1 - random()) / c.draw_weight
   limit 1;
  if fmt is null then return false; end if;

  -- Scoring type: weighted among the allowed ones for this format.
  select s.key into sc
    from public.mode_components c
    join public.scoring_types s on s.key = c.component_key and s.enabled
   where c.mode_id = r.mode_id and c.component_kind = 'scoring' and c.enabled and c.draw_weight > 0
     and coalesce((select rc.allowed from public.rule_compatibility rc
                    where rc.format_key = fmt and rc.component_kind = 'scoring' and rc.component_key = s.key), true)
   order by -ln(1 - random()) / c.draw_weight
   limit 1;
  sc := coalesce(sc, 'correct');

  -- Add-ons: each allowed one joins with its own chance.
  adds := array(
    select a.key from public.mode_components c
      join public.rule_addons a on a.key = c.component_key and a.enabled
     where c.mode_id = r.mode_id and c.component_kind = 'addon' and c.enabled
       and coalesce((select rc.allowed from public.rule_compatibility rc
                      where rc.format_key = fmt and rc.component_kind = 'addon' and rc.component_key = a.key), true)
       and random() < a.draw_chance
     order by a.sort);

  need_media := exists (select 1 from public.rule_addons a
                         where a.key = any (adds) and coalesce((a.params ->> 'requires_media')::boolean, false));
  select id into q from public.game_question_pool(room, cat, fmt, need_media) as id order by random() limit 1;
  if q is null then
    -- No question with media for the memory add-on: drop such add-ons.
    adds := array(select a from unnest(adds) a
                   where not exists (select 1 from public.rule_addons x
                                      where x.key = a and coalesce((x.params ->> 'requires_media')::boolean, false)));
    select id into q from public.game_question_pool(room, cat, fmt, false) as id order by random() limit 1;
  end if;

  update public.room_rounds
     set category_id = cat, question_id = q, format_key = fmt, scoring_key = sc, addons = adds,
         options = public.game_shuffled_options(q, fmt), pick_options = '[]'::jsonb,
         opens_at = null, deadline = null, pick_deadline = null, ended_at = null
   where room_id = room and round = rnd;
  perform public.game_count_question(q, 1, 0, 0);
  return true;
end;
$$;
revoke execute on function public.game_draw_round(uuid, int) from public, anon, authenticated;

create or replace function public.room_categories(room uuid)
returns setof uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  board boolean;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  board := (select m.delivery = 'board_turns' from public.game_modes m where m.id = r.mode_id);
  return query
    select qc.id from public.question_categories qc
     where qc.group_id = any (r.group_ids) and qc.enabled
       and case when board then public.board_category_complete(room, qc.id)
                else exists (select 1 from public.questions q
                               join public.question_modes qm on qm.question_id = q.id
                              where q.category_id = qc.id and q.status = 'approved'
                                and qm.mode_id = r.mode_id
                                and (r.format_key is null or q.format_key = r.format_key)) end;
end;
$$;
revoke execute on function public.room_categories(uuid) from public, anon;
grant execute on function public.room_categories(uuid) to authenticated;

drop function public.list_rooms(text);
create function public.list_rooms(mode_key text)
returns table (id uuid, code text, name text, host_name text, host_gold boolean, host_bot jsonb,
               players int, max_players int, teams_enabled boolean, is_private boolean,
               status text, round int, total_rounds int, rounds int, category_count int,
               question_time_ms int, group_names jsonb, created_at timestamptz, mode_key text,
               format_key text, format_name jsonb)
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
         r.created_at, m.key, r.format_key,
         (select f.name from public.question_formats f where f.key = r.format_key)
  from public.rooms r join public.game_modes m on m.id = r.mode_id
  where (nullif(list_rooms.mode_key, '') is null or m.key = list_rooms.mode_key)
    and m.enabled and r.status in ('waiting', 'playing')
    and (select auth.uid()) is not null
    and not exists (select 1 from public.room_bans b where b.room_id = r.id and b.user_id = (select auth.uid()))
    and exists (select 1 from public.room_players p where p.room_id = r.id and p.status = 'active')
  order by (r.status = 'waiting') desc, r.created_at desc
  limit public.setting_int('room.list_limit')
$$;
revoke execute on function public.list_rooms(text) from public, anon;
grant execute on function public.list_rooms(text) to authenticated;
