-- Step 23, batch B3: per-room lifelines, «play again», question ratings and
-- end-of-match awards. (Top-ten tries per mode and the top-ten rule card
-- shown once were already built in step 20.)
--
-- * Lifelines: the creator picks which of the mode's lifelines the room
--   offers (lifeline_keys, null = all) and how many each player may use in
--   the whole match (lifeline_uses, null = each lifeline's own limit). Still
--   one lifeline per question, chosen on the rule card.
-- * Play again: after the end every active player taps «play again»; when
--   all have, the same room and players go back to the waiting room.
-- * Ratings: 👍/👎 on a question a player was asked, or on the whole match;
--   counted on the question for the dashboard.
-- * Awards: fastest, most accurate and biggest climb (which ones show is the
--   setting awards.enabled).

alter table public.rooms
  add column lifeline_keys text[],
  add column lifeline_uses int check (lifeline_uses is null or lifeline_uses > 0);
alter table public.room_players add column wants_again boolean not null default false;
alter table public.questions
  add column rating_up int not null default 0,
  add column rating_down int not null default 0;

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('room.lifeline_uses_default', '3', 'int', 'rooms', '{"ar": "مرات استخدام وسائل المساعدة لكل لاعب (افتراضي)"}', true),
  ('room.lifeline_uses_max', '7', 'int', 'rooms', '{"ar": "أقصى مرات استخدام وسائل المساعدة لكل لاعب"}', true),
  ('awards.enabled', '["fastest", "accurate", "climber"]', 'json', 'game', '{"ar": "الجوائز في صفحة الفائز"}', true)
on conflict (key) do nothing;

insert into public.ui_texts (key, locale, value) values
  ('room.error.bad_lifelines', 'ar', 'وسائل المساعدة المختارة غير متاحة'),
  ('room.error.bad_lifeline_uses', 'ar', 'عدد مرات الوسائل غير مسموح'),
  ('room.error.not_finished', 'ar', 'اللعبة لم تنتهِ بعد'),
  ('room.error.not_played', 'ar', 'لم يُطرح عليك هذا السؤال')
on conflict (key, locale) do nothing;

-- ---------------------------------------------------------------------------
-- Lifelines per room
-- ---------------------------------------------------------------------------
create or replace function public.game_lifeline_ok(r public.rooms, rr public.room_rounds, uid uuid, lkey text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select r.lifelines
     and (r.lifeline_keys is null or lkey = any (r.lifeline_keys))
     and (r.lifeline_uses is null
          or (select count(*) from public.room_answers ra
               where ra.room_id = r.id and ra.user_id = uid and ra.lifeline is not null) < r.lifeline_uses)
     and exists (select 1 from public.mode_components c
                  where c.mode_id = r.mode_id and c.component_kind = 'lifeline' and c.component_key = lkey and c.enabled)
     and exists (select 1 from public.lifelines l
                  where l.key = lkey and l.enabled
                    and (not (l.params ? 'requires_any')
                         or rr.scoring_key in (select jsonb_array_elements_text(l.params -> 'requires_any'))
                         or rr.addons && array(select jsonb_array_elements_text(l.params -> 'requires_any')))
                    and l.uses_per_match > (select count(*) from public.room_answers ra
                                             where ra.room_id = r.id and ra.user_id = uid and ra.lifeline = lkey))
     and exists (select 1 from public.lifeline_formats lf where lf.lifeline_key = lkey and lf.format_key = rr.format_key)
     and not (lkey in ('swap_question', 'second_chance') and rr.format_key = 'bluff')
$$;
revoke execute on function public.game_lifeline_ok(public.rooms, public.room_rounds, uuid, text) from public, anon, authenticated;

-- settings += {lifeline_keys: [...], lifeline_uses: n}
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

  code := public.gen_room_code();
  insert into public.rooms (code, mode_id, host_id, created_by, is_private, group_ids, question_time_ms,
                            rounds, category_count, max_players, lifelines, lifeline_keys, lifeline_uses,
                            teams_enabled, team_count)
  values (code, m.id, uid, uid, opts ? 'private' and coalesce((settings ->> 'is_private')::boolean, false),
          groups, qtime, rounds, cats, players, lifelines, lkeys, luses,
          teams_on, case when teams_on then tcount else 2 end);
  return code;
end;
$$;
revoke execute on function public.create_room(text, jsonb) from public, anon;

-- Lifelines this player may still use in the match (null = no room limit).
create or replace function public.room_lifeline_uses_left(r public.rooms, uid uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case when r.lifeline_uses is null then null
    else greatest(0, r.lifeline_uses - (select count(*) from public.room_answers ra
                                         where ra.room_id = r.id and ra.user_id = uid and ra.lifeline is not null))::int end
$$;
revoke execute on function public.room_lifeline_uses_left(public.rooms, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Play again
-- ---------------------------------------------------------------------------
create or replace function public.play_again(room uuid, wants boolean default true)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'finished' then perform public.room_error('not_finished'); end if;
  update public.room_players set wants_again = wants
   where room_id = room and user_id = uid and status = 'active';
  if not found then raise exception 'not a member' using errcode = '42501'; end if;
  if exists (select 1 from public.room_players
              where room_id = room and status = 'active' and not wants_again) then
    return false;
  end if;

  -- Everyone still here agreed: same room, same players, back to waiting.
  delete from public.room_answers where room_id = room;
  delete from public.room_rounds where room_id = room;
  delete from public.room_board where room_id = room;
  delete from public.room_category_picks where room_id = room;
  delete from public.kick_votes where room_id = room;
  update public.rooms
     set status = 'waiting', started_at = null, finished_at = null,
         phase = null, phase_started_at = null, phase_deadline = null,
         round = 0, total_rounds = null, leader_ids = '{}', board_order = '{}', board_turn = 0,
         ready_deadline = null, countdown_resets = 0
   where id = room;
  update public.room_players set is_ready = false, phase_ready = null, wants_again = false
   where room_id = room;
  return true;
end;
$$;
revoke execute on function public.play_again(uuid, boolean) from public, anon;

-- ---------------------------------------------------------------------------
-- Question ratings
-- ---------------------------------------------------------------------------
create table public.question_ratings (
  question_id uuid not null references public.questions (id) on delete cascade,
  user_id     uuid not null references auth.users (id) on delete cascade,
  value       smallint not null check (value in (-1, 1)),
  rated_at    timestamptz not null default now(),
  primary key (question_id, user_id)
);
alter table public.question_ratings enable row level security;
create policy question_ratings_select on public.question_ratings for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('questions.review'));

create or replace function public.question_rate_one(q uuid, uid uuid, v int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.question_ratings (question_id, user_id, value) values (q, uid, v)
  on conflict (question_id, user_id) do update set value = excluded.value, rated_at = now();
  update public.questions qq
     set rating_up = (select count(*) from public.question_ratings x where x.question_id = q and x.value = 1),
         rating_down = (select count(*) from public.question_ratings x where x.question_id = q and x.value = -1)
   where qq.id = q;
end;
$$;
revoke execute on function public.question_rate_one(uuid, uuid, int) from public, anon, authenticated;

-- One question the player was asked (in any room).
create or replace function public.rate_question(question uuid, value int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
begin
  if value not in (-1, 1) then perform public.room_error('bad_rating'); end if;
  if not exists (select 1 from public.room_answers a where a.user_id = uid and a.question_id = question) then
    perform public.room_error('not_played');
  end if;
  perform public.question_rate_one(question, uid, value);
end;
$$;
revoke execute on function public.rate_question(uuid, int) from public, anon;

-- Every question of the match this player was asked.
create or replace function public.rate_match(room uuid, value int)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  q uuid;
  n int := 0;
begin
  if value not in (-1, 1) then perform public.room_error('bad_rating'); end if;
  for q in select distinct a.question_id from public.room_answers a
            where a.room_id = room and a.user_id = uid and a.question_id is not null loop
    perform public.question_rate_one(q, uid, value);
    n := n + 1;
  end loop;
  return n;
end;
$$;
revoke execute on function public.rate_match(uuid, int) from public, anon;

-- ---------------------------------------------------------------------------
-- Awards at the end of a match
-- ---------------------------------------------------------------------------
create or replace function public.game_awards(room uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  enabled text[];
  res jsonb := '[]'::jsonb;
  who uuid;
  v1 int;
  v2 int;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  if r.status <> 'finished' then perform public.room_error('not_finished'); end if;
  enabled := array(select jsonb_array_elements_text(coalesce(
    (select s.value::jsonb from public.app_settings s where s.key = 'awards.enabled'), '[]'::jsonb)));

  -- Fastest: lowest average time on correct answers.
  if 'fastest' = any (enabled) then
    who := null;
    select s.user_id, round(s.avg_ms)::int into who, v1 from public.game_standings(room) s
     where s.avg_ms is not null order by s.avg_ms limit 1;
    if who is not null then
      res := res || jsonb_build_array(jsonb_build_object('key', 'fastest', 'user_id', who, 'avg_ms', v1));
    end if;
  end if;

  -- Most accurate: most correct answers (faster breaks a tie).
  if 'accurate' = any (enabled) then
    who := null;
    select s.user_id, s.correct into who, v1 from public.game_standings(room) s
     where s.correct > 0 order by s.correct desc, coalesce(s.avg_ms, 1e12) limit 1;
    if who is not null then
      res := res || jsonb_build_array(jsonb_build_object('key', 'accurate', 'user_id', who,
                                                         'correct', v1, 'of', r.round));
    end if;
  end if;

  -- Biggest climb: from the rank after the first round to the final place.
  if 'climber' = any (enabled) then
    who := null;
    with first_round as (
      select p.user_id,
             rank() over (order by coalesce(sum(a.points) filter (where a.round = 1), 0) desc)::int as rank1
        from public.room_players p
        left join public.room_answers a on a.room_id = p.room_id and a.user_id = p.user_id and a.scored
       where p.room_id = room and p.status = 'active'
       group by p.user_id
    )
    select s.user_id, f.rank1, s.place into who, v1, v2
      from public.game_standings(room) s join first_round f on f.user_id = s.user_id
     where f.rank1 - s.place > 0
     order by f.rank1 - s.place desc, s.place limit 1;
    if who is not null then
      res := res || jsonb_build_array(jsonb_build_object('key', 'climber', 'user_id', who, 'from', v1, 'to', v2));
    end if;
  end if;
  return res;
end;
$$;
revoke execute on function public.game_awards(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- Room state: + lifelines left this match and who wants to play again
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
    'lifeline_uses_left', public.room_lifeline_uses_left(r, uid),
    'players', coalesce((select jsonb_agg(jsonb_build_object(
        'user_id', p.user_id, 'name', p.display_name, 'avatar_id', p.avatar_id, 'team', p.team,
        'team_leader', p.team_leader, 'ready', p.is_ready, 'joined_at', p.joined_at,
        'last_seen_at', p.last_seen_at, 'wants_again', p.wants_again) order by p.joined_at)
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
