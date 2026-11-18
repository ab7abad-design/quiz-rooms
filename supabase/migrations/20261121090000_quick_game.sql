-- Step 19 (quick question): the game engine.
--
-- The server runs every match. A match is a chain of phases with deadlines:
--   intro → per round: transition → rule → question [→ bluff_pick] → reveal
--   → results → … → finished.
-- A phase ends when its deadline passes or earlier when everyone is done
-- (everyone pressed «جاهز», or everyone answered). Phones ask the server to
-- move on (game_advance) when their timer hits zero; the server checks the
-- clock itself, so a phone cannot skip anything. The cron tick is a backup.
--
-- Answers, points and time are decided here only. Players never read the
-- game tables: game_state returns what each player may see, and the correct
-- answers only after the question is over.

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('timer.intro_ms', '20000', 'int', 'timers', '{"ar": "شاشة الشرح قبل أول سؤال"}', true),
  ('timer.answer_grace_ms', '1500', 'int', 'timers',
   '{"ar": "سماحية وصول الإجابة بعد انتهاء الوقت (لتأخر الشبكة)"}', false)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------
alter table public.rooms
  add column phase text check (phase in ('intro', 'transition', 'rule', 'question', 'bluff_pick',
                                         'reveal', 'results', 'finished')),
  add column phase_started_at timestamptz,
  add column phase_deadline   timestamptz,
  add column round            int not null default 0,
  add column total_rounds     int,
  add column leader_ids       uuid[] not null default '{}';

-- "<round>:<phase>" the player pressed «جاهز» on.
alter table public.room_players add column phase_ready text;

create table public.room_rounds (
  room_id      uuid not null references public.rooms (id) on delete cascade,
  round        int not null check (round > 0),
  category_id  uuid references public.question_categories (id) on delete set null,
  question_id  uuid references public.questions (id) on delete set null,
  format_key   text,
  scoring_key  text,
  addons       text[] not null default '{}',
  options      jsonb not null default '[]'::jsonb,  -- shuffled choices / items as players see them
  pick_options jsonb not null default '[]'::jsonb,  -- bluff: [{key, text, correct, authors}]
  opens_at     timestamptz,                         -- answering starts (after the memory show)
  deadline     timestamptz,                         -- answering ends (without extra time)
  pick_deadline timestamptz,
  ended_at     timestamptz,
  primary key (room_id, round)
);

create table public.room_answers (
  room_id         uuid not null,
  round           int not null,
  user_id         uuid not null references auth.users (id) on delete cascade,
  question_id     uuid references public.questions (id) on delete set null,
  options         jsonb,                 -- own choices after «تغيير السؤال»
  attempts        int not null default 0,
  wrong           int not null default 0,
  found           int[] not null default '{}',
  choice          uuid,
  order_ids       uuid[],
  in_place        int not null default 0,
  last_input      text,
  fake            text,
  fake_norm       text,
  wrote_correct   boolean not null default false,
  pick            text,
  picked_at       timestamptz,
  correct         boolean not null default false,
  finished        boolean not null default false,
  answered_at     timestamptz,
  retry_used      boolean not null default false,
  lifeline        text references public.lifelines (key) on update cascade on delete set null,
  lifeline_target uuid references auth.users (id) on delete set null,
  hint            jsonb,
  removed         text[] not null default '{}',
  extra_ms        int not null default 0,
  frozen_until    timestamptz,
  points          int not null default 0,
  scored          boolean not null default false,
  primary key (room_id, round, user_id),
  foreign key (room_id, round) references public.room_rounds (room_id, round) on delete cascade
);
create index room_answers_user_idx on public.room_answers (user_id);

alter table public.room_rounds  enable row level security;
alter table public.room_answers enable row level security;
-- Players read the game only through game_state.
create policy room_rounds_select on public.room_rounds for select to authenticated
  using (public.has_permission('rooms.moderate'));
create policy room_answers_select on public.room_answers for select to authenticated
  using (public.has_permission('rooms.moderate'));

create trigger room_signal after insert or update or delete on public.room_answers
  for each row execute function public.room_signal();

-- ---------------------------------------------------------------------------
-- Question counters: the game may bump times_used / answered / correct
-- (and nothing else) without review rights and without filling the audit log.
-- ---------------------------------------------------------------------------
create or replace function public.guard_question()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  reviewer boolean := public.has_permission('questions.review');
begin
  if (select auth.uid()) is null then
    return coalesce(new, old);  -- server jobs
  end if;

  if tg_op = 'UPDATE' and current_setting('app.question_counters', true) = 'on' then
    if (to_jsonb(new) - 'times_used' - 'times_answered' - 'times_correct' - 'updated_at')
       = (to_jsonb(old) - 'times_used' - 'times_answered' - 'times_correct' - 'updated_at') then
      return new;
    end if;
    raise exception 'counters only' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new.created_by := (select auth.uid());
    if not reviewer then
      new.status := 'pending';
    end if;
    new.times_used := 0;
    new.times_answered := 0;
    new.times_correct := 0;
  elsif tg_op = 'UPDATE' then
    if new.status is distinct from old.status then
      if not reviewer then
        raise exception 'only reviewers can change question status' using errcode = '42501';
      end if;
      new.reviewed_by := (select auth.uid());
      new.reviewed_at := now();
    end if;
    if not reviewer and old.status <> 'pending' then
      raise exception 'only pending questions can be edited without review permission' using errcode = '42501';
    end if;
    new.created_by := old.created_by;
    new.times_used := old.times_used;
    new.times_answered := old.times_answered;
    new.times_correct := old.times_correct;
  elsif tg_op = 'DELETE' then
    if old.times_used > 0 then
      raise exception 'question has been played; disable it instead' using errcode = '23503';
    end if;
    return old;
  end if;
  return new;
end;
$$;

create or replace function public.game_count_question(question uuid, used int, answered int, correct int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if question is null or (used = 0 and answered = 0 and correct = 0) then return; end if;
  perform set_config('app.question_counters', 'on', true);
  perform set_config('app.skip_audit', 'on', true);
  update public.questions
     set times_used = times_used + used,
         times_answered = times_answered + answered,
         times_correct = times_correct + correct
   where id = question;
  perform set_config('app.question_counters', 'off', true);
  perform set_config('app.skip_audit', 'off', true);
end;
$$;
revoke execute on function public.game_count_question(uuid, int, int, int) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
create or replace function public.game_ms(ms int)
returns interval
language sql
immutable
set search_path = ''
as $$ select make_interval(secs => greatest(ms, 0) / 1000.0) $$;
revoke execute on function public.game_ms(int) from public, anon, authenticated;

-- Approved questions a room may still use: category (or any of the room's
-- groups when null), format (or any enabled format of the mode when null),
-- linked to the room's mode, not played in this room yet, with media if asked.
create or replace function public.game_question_pool(room uuid, category uuid, fmt text, need_media boolean)
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select q.id
  from public.rooms r
  join public.questions q on q.status = 'approved'
  join public.question_categories qc on qc.id = q.category_id and qc.enabled
  where r.id = room
    and (case when category is null then qc.group_id = any (r.group_ids) else q.category_id = category end)
    and (case when fmt is null then q.format_key in (
           select c.component_key from public.mode_components c
             join public.question_formats f on f.key = c.component_key and f.enabled
            where c.mode_id = r.mode_id and c.component_kind = 'format' and c.enabled and c.draw_weight > 0)
         else q.format_key = fmt end)
    and exists (select 1 from public.question_modes qm where qm.question_id = q.id and qm.mode_id = r.mode_id)
    and (not need_media or q.media_id is not null)
    and not exists (select 1 from public.room_rounds rr where rr.room_id = room and rr.question_id = q.id)
    and not exists (select 1 from public.room_answers ra where ra.room_id = room and ra.question_id = q.id)
$$;
revoke execute on function public.game_question_pool(uuid, uuid, text, boolean) from public, anon, authenticated;

-- What players see of a question's answers: choices / items in random order.
create or replace function public.game_shuffled_options(question uuid, fmt text)
returns jsonb
language sql
volatile
security definer
set search_path = ''
as $$
  select case when fmt in ('mcq', 'order') then
    coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'text', a.text) order by random())
                from public.question_answers a where a.question_id = question), '[]'::jsonb)
  else '[]'::jsonb end
$$;
revoke execute on function public.game_shuffled_options(uuid, text) from public, anon, authenticated;

-- Lifelines usable this round by anyone (room switch on, mode allows some
-- that fit this round's format).
create or replace function public.game_lifelines_open(room uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select r.lifelines and exists (
    select 1 from public.mode_components c
      join public.lifelines l on l.key = c.component_key and l.enabled and l.uses_per_match > 0
      join public.lifeline_formats lf on lf.lifeline_key = l.key and lf.format_key = rr.format_key
     where c.mode_id = r.mode_id and c.component_kind = 'lifeline' and c.enabled)
  from public.rooms r
  join public.room_rounds rr on rr.room_id = r.id and rr.round = r.round
  where r.id = room
$$;
-- Rule card length: the spinning draw (when enabled) + the card itself
-- + the lifeline window when lifelines can be used this round.
create or replace function public.game_rule_ms(room uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select duration_ms from public.transition_screens where key = 'rule_draw' and enabled), 0)
       + public.setting_int('timer.rule_card_ms')
       + case when public.game_lifelines_open(room) then public.setting_int('timer.lifeline_window_ms') else 0 end
$$;

revoke execute on function public.game_lifelines_open(uuid) from public, anon, authenticated;
revoke execute on function public.game_rule_ms(uuid) from public, anon, authenticated;

-- Animated screens before a round: «استعد» before the first, «الجولة x من y»
-- each time, «الجولة الأخيرة» before the last.
create or replace function public.game_transition_keys(rnd int, total int)
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(key order by sort), '{}')
  from public.transition_screens
  where enabled
    and ((key = 'countdown' and rnd = 1)
      or key = 'round_x_of_y'
      or (key = 'last_round' and rnd = total and total > 1))
$$;
revoke execute on function public.game_transition_keys(int, int) from public, anon, authenticated;

create or replace function public.game_set_phase(room uuid, ph text, ms int)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.rooms
     set phase = ph, phase_started_at = now(), phase_deadline = now() + public.game_ms(ms)
   where id = room
$$;
revoke execute on function public.game_set_phase(uuid, text, int) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Start: plan the rounds' categories
-- ---------------------------------------------------------------------------
-- Every pick guarantees one question from its category (a category picked
-- twice counts twice); the remaining rounds go to other categories of the
-- creator's groups at random.
create or replace function public.game_start(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  m public.game_modes;
  total int;
  cats uuid[];
  extra uuid[];
  i int := 0;
begin
  select * into r from public.rooms where id = room for update;
  select * into m from public.game_modes where id = r.mode_id;
  if m.delivery <> 'all' then return; end if;  -- the category board has its own flow (step 21)

  total := greatest(1, coalesce(r.rounds, public.setting_int('room.rounds_default')));
  cats := array(select category_id from public.room_category_picks where room_id = room order by random());
  cats := cats[1:total];

  extra := array(
    select qc.id from public.question_categories qc
     where qc.group_id = any (r.group_ids) and qc.enabled
       and (r.host_id is null or public.can_pick_category(r.host_id, qc.id))
       and exists (select 1 from public.game_question_pool(room, qc.id, null, false))
     order by (qc.id = any (cats)), random());
  while coalesce(array_length(cats, 1), 0) < total loop
    if coalesce(array_length(extra, 1), 0) = 0 then
      cats := cats || null::uuid;  -- drawn from any category later
    else
      cats := cats || extra[1 + i % array_length(extra, 1)];
      i := i + 1;
    end if;
  end loop;

  delete from public.room_rounds where room_id = room;
  insert into public.room_rounds (room_id, round, category_id)
  select room, c.ord::int, c.cat from unnest(cats) with ordinality as c(cat, ord);

  update public.room_players set phase_ready = null where room_id = room;
  update public.rooms
     set total_rounds = total, round = 0, leader_ids = '{}',
         phase = 'intro', phase_started_at = now(),
         phase_deadline = now() + public.game_ms(public.setting_int('timer.intro_ms'))
   where id = room;
end;
$$;
revoke execute on function public.game_start(uuid) from public, anon, authenticated;

create or replace function public.game_on_start()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'waiting' and new.status = 'playing' then
    perform public.game_start(new.id);
  end if;
  return null;
end;
$$;
revoke execute on function public.game_on_start() from public, anon, authenticated;

create trigger game_on_start after update of status on public.rooms
  for each row execute function public.game_on_start();

-- ---------------------------------------------------------------------------
-- The draw: format + scoring type + add-ons, then a question
-- ---------------------------------------------------------------------------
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
  if cat is null or not exists (select 1 from public.game_question_pool(room, cat, null, false)) then
    select qc.id into cat from public.question_categories qc
     where qc.group_id = any (r.group_ids) and qc.enabled
       and exists (select 1 from public.game_question_pool(room, qc.id, null, false))
     order by random() limit 1;
    if cat is null then return false; end if;
  end if;

  -- Format: weighted among the mode's enabled formats that still have questions here.
  select f.key into fmt
    from public.mode_components c
    join public.question_formats f on f.key = c.component_key and f.enabled
   where c.mode_id = r.mode_id and c.component_kind = 'format' and c.enabled and c.draw_weight > 0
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

-- ---------------------------------------------------------------------------
-- Phase steps
-- ---------------------------------------------------------------------------
create or replace function public.game_begin_round(room uuid, rnd int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  total int;
begin
  select total_rounds into total from public.rooms where id = room;
  if rnd > total or not public.game_draw_round(room, rnd) then
    -- Out of rounds or out of questions: the match ends here.
    update public.rooms set total_rounds = rnd - 1 where id = room;
    delete from public.room_rounds where room_id = room and round >= rnd;
    perform public.game_finish(room);
    return;
  end if;
  update public.rooms set round = rnd where id = room;
  perform public.game_set_phase(room, 'transition',
    coalesce((select sum(duration_ms)::int from public.transition_screens
               where key = any (public.game_transition_keys(rnd, total))), 0));
end;
$$;
revoke execute on function public.game_begin_round(uuid, int) from public, anon, authenticated;

create or replace function public.game_open_question(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  rr public.room_rounds;
  show_ms int := 0;
  opens timestamptz;
  ends timestamptz;
  max_extra int;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select coalesce(max((a.params ->> 'show_ms')::int), 0) into show_ms
    from public.rule_addons a where a.key = any (rr.addons) and a.params ? 'show_ms';
  opens := now() + public.game_ms(show_ms);
  ends := opens + public.game_ms(r.question_time_ms);
  update public.room_rounds set opens_at = opens, deadline = ends where room_id = room and round = r.round;

  insert into public.room_answers (room_id, round, user_id, question_id)
  select room, r.round, p.user_id, rr.question_id
    from public.room_players p where p.room_id = room and p.status = 'active'
  on conflict do nothing;

  -- «تجميد منافس»: the target answers only after the freeze.
  update public.room_answers t
     set frozen_until = greatest(coalesce(t.frozen_until, opens),
                                 opens + public.game_ms(coalesce((l.params ->> 'seconds')::int, 0) * 1000))
    from public.room_answers s
    join public.lifelines l on l.key = s.lifeline
   where s.room_id = room and s.round = r.round and s.lifeline = 'freeze'
     and t.room_id = room and t.round = r.round and t.user_id = s.lifeline_target;

  select coalesce(max(extra_ms), 0) into max_extra from public.room_answers where room_id = room and round = r.round;
  update public.rooms
     set phase = 'question', phase_started_at = now(),
         phase_deadline = ends + public.game_ms(max_extra + public.setting_int('timer.answer_grace_ms'))
   where id = room;
end;
$$;
revoke execute on function public.game_open_question(uuid) from public, anon, authenticated;

-- Bluff, stage 2: the fake answers (similar ones merged) plus the real one,
-- without names.
create or replace function public.game_open_bluff_pick(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  rr public.room_rounds;
  opts jsonb;
  ends timestamptz;
  a record;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;

  select jsonb_agg(o order by random()) into opts from (
    select jsonb_build_object('key', 'c', 'text', (select qa.text from public.question_answers qa
                                                     where qa.question_id = rr.question_id and qa.is_correct
                                                     order by qa.position limit 1),
                              'correct', true, 'authors', '[]'::jsonb) as o
    union all
    select jsonb_build_object('key', left(md5(f.fake_norm), 10), 'text', min(f.fake), 'correct', false,
                              'authors', jsonb_agg(f.user_id))
      from public.room_answers f
     where f.room_id = room and f.round = r.round and f.fake_norm is not null
     group by f.fake_norm
  ) x;

  ends := now() + public.game_ms(r.question_time_ms);
  update public.room_rounds set pick_options = coalesce(opts, '[]'::jsonb), pick_deadline = ends
   where room_id = room and round = r.round;

  -- «حذف إجابتين»: two fakes (not the player's own) disappear for them.
  for a in select user_id, lifeline from public.room_answers
            where room_id = room and round = r.round and lifeline = 'remove_two' loop
    update public.room_answers
       set removed = array(
         select o ->> 'key' from jsonb_array_elements(coalesce(opts, '[]'::jsonb)) o
          where not (o ->> 'correct')::boolean and not (o -> 'authors') ? a.user_id::text
          order by random()
          limit coalesce((select (params ->> 'remove')::int from public.lifelines where key = 'remove_two'), 2))
     where room_id = room and round = r.round and user_id = a.user_id;
  end loop;

  update public.rooms
     set phase = 'bluff_pick', phase_started_at = now(),
         phase_deadline = ends + public.game_ms(public.setting_int('timer.answer_grace_ms'))
   where id = room;
end;
$$;
revoke execute on function public.game_open_bluff_pick(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Scoring (mirrors packages/game_core/lib/src/scoring.dart)
-- ---------------------------------------------------------------------------
create or replace function public.game_score_round(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  rr public.room_rounds;
  m public.game_modes;
  fp jsonb;
  sp jsonb;
  speed boolean;
  first_on boolean;
  first_bonus int;
  mem_bonus int := 0;
  mult_formats text[];
  a record;
  base numeric;
  units int;
  pts numeric;
  fooled int;
  first_at timestamptz;
  items int;
  rank_points jsonb;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  if rr.ended_at is not null then return; end if;
  select * into m from public.game_modes where id = r.mode_id;
  select params into fp from public.question_formats where key = rr.format_key;
  select params into sp from public.scoring_types where key = 'speed';
  speed := rr.scoring_key = 'speed';
  first_on := 'first_correct' = any (rr.addons);
  select coalesce((params ->> 'bonus')::int, 0) into first_bonus from public.rule_addons where key = 'first_correct';
  if 'memory' = any (rr.addons) then
    select coalesce((params ->> 'bonus_per_correct')::int, 0) into mem_bonus from public.rule_addons where key = 'memory';
  end if;
  mult_formats := array(select jsonb_array_elements_text(coalesce(sp -> 'multiplier_formats', '[]')));
  rank_points := coalesce(fp -> 'rank_points', '[]');

  select min(answered_at) into first_at from public.room_answers
   where room_id = room and round = r.round and correct;

  for a in
    select x.*, rank() over (partition by x.qualifies order by x.t) as spd
    from (
      select ra.*,
             case rr.format_key
               when 'top_ten' then cardinality(ra.found) > 0
               when 'order' then ra.in_place > 0
               when 'bluff' then ra.pick = 'c'
               else ra.correct
             end as qualifies,
             coalesce(case when rr.format_key = 'bluff' then ra.picked_at else ra.answered_at end, 'infinity') as t
      from public.room_answers ra
      where ra.room_id = room and ra.round = r.round
    ) x
  loop
    base := 0; units := 0; fooled := 0;
    case rr.format_key
      when 'top_ten' then
        select coalesce(sum((rank_points ->> (p - 1))::numeric), 0), count(*) into base, units
          from unnest(a.found) p;
      when 'order' then
        items := jsonb_array_length(coalesce(a.options, rr.options));
        base := a.in_place * coalesce((fp ->> 'points_per_item')::int, 0)
              + case when items > 0 and a.in_place = items then coalesce((fp ->> 'full_order_bonus')::int, 0) else 0 end;
        units := a.in_place;
      when 'bluff' then
        if a.pick = 'c' then base := coalesce((fp ->> 'pick_correct_points')::int, 0); units := 1; end if;
        if a.fake_norm is not null then
          select count(*) into fooled from public.room_answers o
           where o.room_id = room and o.round = r.round and o.user_id <> a.user_id
             and o.pick = left(md5(a.fake_norm), 10);
        end if;
      else
        if a.correct then base := coalesce((fp ->> 'points')::int, 0); units := 1; end if;
    end case;

    if first_on and rr.format_key <> 'top_ten' then
      -- First correct answer only, plus the bonus; the scoring type is ignored.
      pts := case when a.correct and a.answered_at = first_at then base + first_bonus else 0 end;
      units := case when pts > 0 then units else 0 end;
    elsif speed and not first_on and a.qualifies then
      if rr.format_key = any (mult_formats) then
        pts := base * coalesce((sp -> 'multipliers' ->> (least(a.spd, jsonb_array_length(sp -> 'multipliers')) - 1)::int)::numeric, 1);
      else
        pts := coalesce((sp -> 'points' ->> (least(a.spd, jsonb_array_length(sp -> 'points')) - 1)::int)::numeric, base);
      end if;
    else
      pts := base;
    end if;

    if rr.format_key = 'bluff' then
      pts := pts + fooled * coalesce((fp ->> 'fooled_points_each')::int, 0)
                 + case when a.wrote_correct then coalesce((fp ->> 'wrote_correct_points')::int, 0) else 0 end;
    end if;
    pts := pts + mem_bonus * units;
    if a.lifeline = 'double' then
      pts := pts * coalesce((select (params ->> 'multiplier')::numeric from public.lifelines where key = 'double'), 2);
    end if;

    update public.room_answers set points = round(pts)::int, scored = true
     where room_id = room and round = r.round and user_id = a.user_id;

    -- Statistics.
    if a.attempts > 0 or a.choice is not null or a.order_ids is not null or a.fake is not null or a.pick is not null then
      perform public.game_count_question(a.question_id, 0, 1, case when a.qualifies then 1 else 0 end);
      update public.player_stats
         set answers_total = answers_total + 1,
             answers_correct = answers_correct + case when a.qualifies then 1 else 0 end,
             updated_at = now()
       where user_id = a.user_id;
      if rr.category_id is not null then
        insert into public.player_stats_breakdown (user_id, mode_id, category_id, answers_total, answers_correct)
        values (a.user_id, m.id, rr.category_id, 1, case when a.qualifies then 1 else 0 end)
        on conflict (user_id, mode_id, category_id) do update
          set answers_total = public.player_stats_breakdown.answers_total + 1,
              answers_correct = public.player_stats_breakdown.answers_correct + excluded.answers_correct;
      end if;
    end if;
  end loop;

  update public.room_rounds set ended_at = now() where room_id = room and round = r.round;
end;
$$;
revoke execute on function public.game_score_round(uuid) from public, anon, authenticated;

-- Standings: points, then more correct answers, then faster on average.
create or replace function public.game_standings(room uuid)
returns table (user_id uuid, team int, points int, correct int, avg_ms numeric, place int)
language sql
stable
security definer
set search_path = ''
as $$
  with per as (
    select p.user_id, p.team,
           coalesce(sum(a.points), 0)::int as points,
           count(*) filter (where a.correct or cardinality(a.found) > 0 or a.in_place > 0 or a.pick = 'c')::int as correct,
           avg(extract(epoch from (a.answered_at - rr.opens_at)) * 1000)
             filter (where a.correct and a.answered_at is not null) as avg_ms
      from public.room_players p
      left join public.room_answers a on a.room_id = p.room_id and a.user_id = p.user_id and a.scored
      left join public.room_rounds rr on rr.room_id = a.room_id and rr.round = a.round
     where p.room_id = room and p.status = 'active'
     group by p.user_id, p.team
  )
  select user_id, team, points, correct, avg_ms,
         rank() over (order by points desc, correct desc, coalesce(avg_ms, 1e12))::int
    from per
$$;
revoke execute on function public.game_standings(uuid) from public, anon, authenticated;

create or replace function public.game_team_standings(room uuid)
returns table (team int, points int, correct int, avg_ms numeric, place int)
language sql
stable
security definer
set search_path = ''
as $$
  with per as (
    select s.team, sum(s.points)::int as points, sum(s.correct)::int as correct, avg(s.avg_ms) as avg_ms
      from public.game_standings(room) s
     where s.team is not null
     group by s.team
  )
  select team, points, correct, avg_ms,
         rank() over (order by points desc, correct desc, coalesce(avg_ms, 1e12))::int
    from per
$$;
revoke execute on function public.game_team_standings(uuid) from public, anon, authenticated;

create or replace function public.game_finish(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  winners uuid[];
begin
  select * into r from public.rooms where id = room;
  if r.teams_enabled then
    winners := array(select s.user_id from public.game_standings(room) s
                      where s.team in (select t.team from public.game_team_standings(room) t where t.place = 1 and t.points > 0));
  else
    winners := array(select s.user_id from public.game_standings(room) s where s.place = 1 and s.points > 0);
  end if;

  update public.player_stats ps
     set matches = matches + 1,
         wins = wins + case when ps.user_id = any (winners) then 1 else 0 end,
         updated_at = now()
   where ps.user_id in (select p.user_id from public.room_players p where p.room_id = room and p.status = 'active');

  update public.rooms
     set status = 'finished', finished_at = now(), leader_ids = winners,
         phase = 'finished', phase_started_at = now(),
         phase_deadline = now() + public.game_ms(coalesce(
           (select duration_ms from public.transition_screens where key = 'winner' and enabled), 0))
   where id = room;
end;
$$;
revoke execute on function public.game_finish(uuid) from public, anon, authenticated;

-- One step forward from the current phase.
create or replace function public.game_next(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  fmt text;
  leaders uuid[];
begin
  select * into r from public.rooms where id = room;
  select format_key into fmt from public.room_rounds where room_id = room and round = r.round;
  update public.room_players set phase_ready = null where room_id = room and phase_ready is not null;

  case r.phase
    when 'intro' then
      perform public.game_begin_round(room, 1);
    when 'transition' then
      perform public.game_set_phase(room, 'rule', public.game_rule_ms(room));
    when 'rule' then
      perform public.game_open_question(room);
    when 'question' then
      if fmt = 'bluff' then
        perform public.game_open_bluff_pick(room);
      else
        perform public.game_score_round(room);
        perform public.game_set_phase(room, 'reveal', public.setting_int('timer.reveal_ms'));
      end if;
    when 'bluff_pick' then
      perform public.game_score_round(room);
      perform public.game_set_phase(room, 'reveal', public.setting_int('timer.reveal_ms'));
    when 'reveal' then
      leaders := array(select s.user_id from public.game_standings(room) s where s.place = 1 and s.points > 0);
      perform public.game_set_phase(room, 'results', public.setting_int('timer.results_ms'));
      update public.rooms set leader_ids = leaders where id = room;
    when 'results' then
      perform public.game_begin_round(room, r.round + 1);
    else
      null;
  end case;
end;
$$;
revoke execute on function public.game_next(uuid) from public, anon, authenticated;

-- Can the current phase end before its deadline?
create or replace function public.game_everyone_done(room uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  rr public.room_rounds;
  key text;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  key := r.round || ':' || r.phase;

  if r.phase = 'question' then
    if 'first_correct' = any (rr.addons) and rr.format_key <> 'top_ten'
       and exists (select 1 from public.room_answers where room_id = room and round = r.round and correct) then
      return true;
    end if;
    if rr.format_key = 'top_ten' and 'first_correct' = any (rr.addons)
       and (select count(distinct p) from public.room_answers a, unnest(a.found) p
             where a.room_id = room and a.round = r.round)
           >= (select count(*) from public.question_answers where question_id = rr.question_id and is_correct) then
      return true;
    end if;
    return not exists (
      select 1 from public.room_players p
        left join public.room_answers a on a.room_id = room and a.round = r.round and a.user_id = p.user_id
       where p.room_id = room and p.status = 'active' and not coalesce(a.finished, false));
  elsif r.phase = 'bluff_pick' then
    return not exists (
      select 1 from public.room_players p
        left join public.room_answers a on a.room_id = room and a.round = r.round and a.user_id = p.user_id
       where p.room_id = room and p.status = 'active'
         and not coalesce(a.wrote_correct, false) and a.pick is null);
  elsif r.phase in ('intro', 'transition', 'rule', 'reveal', 'results') then
    return not exists (select 1 from public.room_players p
                        where p.room_id = room and p.status = 'active' and p.phase_ready is distinct from key);
  end if;
  return false;
end;
$$;
revoke execute on function public.game_everyone_done(uuid) from public, anon, authenticated;

-- Moves on when the phase is over. Safe to call any number of times.
create or replace function public.game_try_advance(room uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
begin
  select * into r from public.rooms where id = room for update;
  if not found or r.status <> 'playing' or r.phase is null or r.phase = 'finished' then return false; end if;
  if now() >= r.phase_deadline or public.game_everyone_done(room) then
    perform public.game_next(room);
    return true;
  end if;
  return false;
end;
$$;
revoke execute on function public.game_try_advance(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Player actions
-- ---------------------------------------------------------------------------
create or replace function public.game_require_player(room uuid)
returns public.rooms
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  if r.status <> 'playing' then perform public.room_error('not_playing'); end if;
  return r;
end;
$$;
revoke execute on function public.game_require_player(uuid) from public, anon, authenticated;

create or replace function public.game_advance(room uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  return public.game_try_advance(room);
end;
$$;
revoke execute on function public.game_advance(uuid) from public, anon;

create or replace function public.game_ready(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms := public.game_require_player(room);
begin
  update public.room_players set phase_ready = r.round || ':' || r.phase
   where room_id = room and user_id = (select auth.uid());
  perform public.game_try_advance(room);
end;
$$;
revoke execute on function public.game_ready(uuid) from public, anon;

-- answer: {choice: id} (choices) | {text} (typed, top ten, bluff fake)
--       | {order: [id, …]} (order) | {pick: key} (bluff, stage 2)
-- Returns {result, …}: correct | wrong | retry | repeat | locked | saved |
-- write_fake (bluff: you wrote the real answer, now write a fake).
create or replace function public.game_answer(room uuid, answer jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms := public.game_require_player(room);
  rr public.room_rounds;
  a public.room_answers;
  fp jsonb;
  mt record;
  pos int;
  ids uuid[];
  correct_ids uuid[];
  result jsonb;
  total_answers int;
  own_deadline timestamptz;
begin
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select * into a from public.room_answers where room_id = room and round = r.round and user_id = uid for update;
  if not found then perform public.room_error('wrong_phase'); end if;
  select params into fp from public.question_formats where key = rr.format_key;

  -- Bluff, stage 2.
  if r.phase = 'bluff_pick' then
    if now() > rr.pick_deadline + public.game_ms(public.setting_int('timer.answer_grace_ms')) then
      perform public.room_error('too_late');
    end if;
    if a.wrote_correct then perform public.room_error('cannot_pick'); end if;
    if a.pick is not null then perform public.room_error('already_answered'); end if;
    if not exists (select 1 from jsonb_array_elements(rr.pick_options) o
                    where o ->> 'key' = answer ->> 'pick' and not (o ->> 'key') = any (a.removed)) then
      perform public.room_error('bad_answer');
    end if;
    if a.fake_norm is not null and answer ->> 'pick' = left(md5(a.fake_norm), 10) then
      perform public.room_error('own_fake');
    end if;
    update public.room_answers set pick = answer ->> 'pick', picked_at = now()
     where room_id = room and round = r.round and user_id = uid;
    perform public.game_try_advance(room);
    return jsonb_build_object('result', 'saved');
  end if;

  if r.phase <> 'question' then perform public.room_error('wrong_phase'); end if;
  own_deadline := rr.deadline + public.game_ms(a.extra_ms);
  if now() < rr.opens_at then perform public.room_error('not_open'); end if;
  if a.frozen_until is not null and now() < a.frozen_until then perform public.room_error('frozen'); end if;
  if now() > own_deadline + public.game_ms(public.setting_int('timer.answer_grace_ms')) then
    perform public.room_error('too_late');
  end if;
  if a.finished then perform public.room_error('already_answered'); end if;

  case rr.format_key
    when 'mcq' then
      if not exists (select 1 from jsonb_array_elements(coalesce(a.options, rr.options)) o
                      where o ->> 'id' = answer ->> 'choice')
         or (answer ->> 'choice') = any (a.removed) then
        perform public.room_error('bad_answer');
      end if;
      if (select is_correct from public.question_answers where id = (answer ->> 'choice')::uuid) then
        update public.room_answers set choice = (answer ->> 'choice')::uuid, correct = true, finished = true,
               answered_at = now(), attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'correct');
      elsif a.lifeline = 'second_chance' and not a.retry_used then
        update public.room_answers set retry_used = true, wrong = wrong + 1, attempts = attempts + 1,
               removed = removed || (answer ->> 'choice')
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'retry');
      else
        update public.room_answers set choice = (answer ->> 'choice')::uuid, finished = true,
               wrong = wrong + 1, attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'wrong');
      end if;

    when 'typed' then
      if length(btrim(coalesce(answer ->> 'text', ''))) = 0 then perform public.room_error('bad_answer'); end if;
      select * into mt from public.match_answer(a.question_id, answer ->> 'text');
      if coalesce(mt.matched, false) then
        update public.room_answers set last_input = answer ->> 'text', correct = true, finished = true,
               answered_at = now(), attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'correct', 'answer', mt.answer_text);
      elsif a.lifeline = 'second_chance' and not a.retry_used then
        update public.room_answers set last_input = answer ->> 'text', retry_used = true,
               wrong = wrong + 1, attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'retry');
      else
        update public.room_answers set last_input = answer ->> 'text', finished = true,
               wrong = wrong + 1, attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'wrong');
      end if;

    when 'top_ten' then
      if length(btrim(coalesce(answer ->> 'text', ''))) = 0 then perform public.room_error('bad_answer'); end if;
      select count(*) into total_answers from public.question_answers where question_id = a.question_id and is_correct;
      select * into mt from public.match_answer(a.question_id, answer ->> 'text');
      pos := case when coalesce(mt.matched, false) then mt.answer_position end;
      if pos is not null and pos = any (a.found) then
        return jsonb_build_object('result', 'repeat', 'position', pos, 'answer', mt.answer_text);
      end if;
      if pos is not null and 'first_correct' = any (rr.addons)
         and exists (select 1 from public.room_answers o
                      where o.room_id = room and o.round = r.round and o.user_id <> uid and pos = any (o.found)) then
        -- Locked by the first finder: no attempt lost.
        return jsonb_build_object('result', 'locked', 'position', pos, 'answer', mt.answer_text);
      end if;
      update public.room_answers
         set last_input = answer ->> 'text',
             attempts = attempts + 1,
             wrong = wrong + case when pos is null then 1 else 0 end,
             found = case when pos is null then found else found || pos end,
             correct = correct or pos is not null,
             answered_at = case when pos is not null and answered_at is null then now() else answered_at end,
             finished = attempts + 1 >= coalesce((fp ->> 'attempts')::int, 3)
                        or cardinality(found) + case when pos is null then 0 else 1 end >= total_answers
       where room_id = room and round = r.round and user_id = uid;
      result := case when pos is null then jsonb_build_object('result', 'wrong')
                     else jsonb_build_object('result', 'correct', 'position', pos, 'answer', mt.answer_text) end;

    when 'order' then
      ids := array(select jsonb_array_elements_text(answer -> 'order')::uuid);
      if coalesce(array_length(ids, 1), 0) <> jsonb_array_length(coalesce(a.options, rr.options))
         or exists (select 1 from unnest(ids) i
                     where not exists (select 1 from jsonb_array_elements(coalesce(a.options, rr.options)) o
                                        where (o ->> 'id')::uuid = i))
         or (select count(distinct i) from unnest(ids) i) <> array_length(ids, 1) then
        perform public.room_error('bad_answer');
      end if;
      correct_ids := array(select id from public.question_answers where question_id = a.question_id order by position);
      update public.room_answers
         set order_ids = ids, finished = true, answered_at = now(), attempts = 1,
             in_place = (select count(*) from generate_subscripts(ids, 1) i where ids[i] = correct_ids[i]),
             correct = ids = correct_ids
       where room_id = room and round = r.round and user_id = uid
       returning jsonb_build_object('result', case when correct then 'correct' else 'saved' end,
                                    'in_place', in_place) into result;

    when 'bluff' then
      if length(btrim(coalesce(answer ->> 'text', ''))) = 0 then perform public.room_error('bad_answer'); end if;
      select * into mt from public.match_answer(a.question_id, answer ->> 'text');
      if coalesce(mt.matched, false) then
        if a.wrote_correct then perform public.room_error('too_close'); end if;
        update public.room_answers set wrote_correct = true, correct = true, answered_at = now(),
               attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'write_fake');
      else
        update public.room_answers
           set fake = btrim(answer ->> 'text'), fake_norm = public.normalize_ar(answer ->> 'text'),
               finished = true, attempts = attempts + 1
         where room_id = room and round = r.round and user_id = uid;
        result := jsonb_build_object('result', 'saved');
      end if;

    else
      perform public.room_error('bad_answer');
  end case;

  perform public.game_try_advance(room);
  return result;
end;
$$;
revoke execute on function public.game_answer(uuid, jsonb) from public, anon;

-- Lifelines are chosen in the rule phase (after the rule card, before the
-- question), one per question, within each lifeline's uses per match.
create or replace function public.game_lifeline_ok(r public.rooms, rr public.room_rounds, uid uuid, lkey text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select r.lifelines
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

create or replace function public.game_use_lifeline(room uuid, lifeline text, target uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms := public.game_require_player(room);
  rr public.room_rounds;
  a public.room_answers;
  l public.lifelines;
  q uuid;
  need_media boolean;
  hint jsonb;
  removed text[] := '{}';
  my_team int;
begin
  if r.phase <> 'rule' then perform public.room_error('wrong_phase'); end if;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select * into l from public.lifelines where key = lifeline;

  insert into public.room_answers (room_id, round, user_id, question_id)
  values (room, r.round, uid, rr.question_id) on conflict do nothing;
  select * into a from public.room_answers where room_id = room and round = r.round and user_id = uid for update;
  if a.lifeline is not null then perform public.room_error('lifeline_used'); end if;
  if not public.game_lifeline_ok(r, rr, uid, lifeline) then perform public.room_error('lifeline_unavailable'); end if;

  if l.affects_others then
    select team into my_team from public.room_players where room_id = room and user_id = uid;
    if target is null or target = uid or not exists (
         select 1 from public.room_players p where p.room_id = room and p.user_id = target and p.status = 'active'
            and (not r.teams_enabled or p.team is distinct from my_team)) then
      perform public.room_error('bad_target');
    end if;
  else
    target := null;
  end if;

  case lifeline
    when 'remove_two' then
      if rr.format_key = 'mcq' then
        removed := array(select (o ->> 'id') from jsonb_array_elements(rr.options) o
                          where not (select qa.is_correct from public.question_answers qa where qa.id = (o ->> 'id')::uuid)
                          order by random() limit coalesce((l.params ->> 'remove')::int, 2));
      end if;  -- bluff: applied when the fakes are shown
    when 'extra_time' then
      update public.room_answers set extra_ms = coalesce((l.params ->> 'seconds')::int, 0) * 1000
       where room_id = room and round = r.round and user_id = uid;
    when 'hint' then
      hint := case rr.format_key
        when 'typed' then (select jsonb_build_object('kind', 'first_letter', 'text', left(qa.text, 1))
                             from public.question_answers qa where qa.question_id = a.question_id and qa.is_correct
                             order by qa.position limit 1)
        when 'order' then (select jsonb_build_object('kind', 'item', 'id', qa.id, 'text', qa.text, 'position', qa.position)
                             from public.question_answers qa where qa.question_id = a.question_id
                             order by random() limit 1)
        when 'top_ten' then (select jsonb_build_object('kind', 'answer', 'text', qa.text, 'position', qa.position)
                               from public.question_answers qa where qa.question_id = a.question_id and qa.is_correct
                               order by random() limit 1)
      end;
    when 'swap_question' then
      need_media := exists (select 1 from public.rule_addons x
                             where x.key = any (rr.addons) and coalesce((x.params ->> 'requires_media')::boolean, false));
      select id into q from public.game_question_pool(room, rr.category_id, rr.format_key, need_media) as id
       order by random() limit 1;
      if q is null then
        select id into q from public.game_question_pool(room, null, rr.format_key, need_media) as id
         order by random() limit 1;
      end if;
      if q is null then perform public.room_error('no_other_question'); end if;
      update public.room_answers set question_id = q, options = public.game_shuffled_options(q, rr.format_key)
       where room_id = room and round = r.round and user_id = uid;
      perform public.game_count_question(q, 1, 0, 0);
    else
      null;  -- double, second_chance, freeze: applied later
  end case;

  update public.room_answers
     set lifeline = game_use_lifeline.lifeline, lifeline_target = target, hint = game_use_lifeline.hint,
         removed = game_use_lifeline.removed
   where room_id = room and round = r.round and user_id = uid;
  return jsonb_build_object('result', 'used');
end;
$$;
revoke execute on function public.game_use_lifeline(uuid, text, uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- What one player sees
-- ---------------------------------------------------------------------------
create or replace function public.game_state(room uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms;
  rr public.room_rounds;
  me public.room_answers;
  q public.questions;
  med public.media;
  key text;
  shown boolean;     -- the question is on screen (or is_over)
  is_over boolean;   -- the question is over: answers may be shown
  res jsonb;
  names jsonb;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select * into me from public.room_answers where room_id = room and round = r.round and user_id = uid;
  key := r.round || ':' || r.phase;
  shown := r.phase in ('question', 'bluff_pick', 'reveal', 'results');
  is_over := r.phase in ('reveal', 'results', 'finished') and rr.ended_at is not null;
  select coalesce(jsonb_object_agg(p.user_id, p.display_name), '{}') into names
    from public.room_players p where p.room_id = room;

  res := jsonb_build_object(
    'server_now', now(),
    'status', r.status,
    'phase', r.phase,
    'round', r.round,
    'total_rounds', r.total_rounds,
    'phase_started_at', r.phase_started_at,
    'phase_deadline', r.phase_deadline,
    'teams', r.teams_enabled,
    'i_am_ready', (select phase_ready = key from public.room_players where room_id = room and user_id = uid),
    'transitions', case when r.phase = 'transition' then coalesce((
        select jsonb_agg(jsonb_build_object('key', t.key, 'text_key', t.text_key, 'duration_ms', t.duration_ms,
                                            'animation', t.animation, 'sound_key', t.sound_key) order by t.sort)
          from public.transition_screens t where t.key = any (public.game_transition_keys(r.round, r.total_rounds))),
        '[]'::jsonb) end,
    'players', coalesce((select jsonb_agg(jsonb_build_object(
        'user_id', p.user_id, 'name', p.display_name, 'avatar_id', p.avatar_id, 'team', p.team,
        'ready', p.phase_ready = key,
        'answered', coalesce(a.finished or a.pick is not null, false),
        'lifeline', case when is_over then a.lifeline end) order by p.joined_at)
      from public.room_players p
      left join public.room_answers a on a.room_id = room and a.round = r.round and a.user_id = p.user_id
      where p.room_id = room and p.status = 'active'), '[]'::jsonb),
    'standings', coalesce((select jsonb_agg(jsonb_build_object(
        'user_id', s.user_id, 'team', s.team, 'points', s.points, 'correct', s.correct, 'place', s.place)
        order by s.place, names ->> s.user_id::text)
      from public.game_standings(room) s), '[]'::jsonb),
    'team_standings', case when r.teams_enabled then coalesce((select jsonb_agg(jsonb_build_object(
        'team', t.team, 'points', t.points, 'place', t.place) order by t.place, t.team)
      from public.game_team_standings(room) t), '[]'::jsonb) end,
    'leader_ids', to_jsonb(r.leader_ids)
  );

  if rr.room_id is not null and r.phase not in ('intro', 'transition') then
    res := res || jsonb_build_object('rule', jsonb_build_object(
      'format', (select jsonb_build_object('key', f.key, 'name', f.name, 'params', f.params)
                   from public.question_formats f where f.key = rr.format_key),
      'scoring', (select jsonb_build_object('key', s.key, 'name', s.name)
                    from public.scoring_types s where s.key = rr.scoring_key),
      'addons', coalesce((select jsonb_agg(jsonb_build_object('key', x.key, 'name', x.name, 'params', x.params)
                                            order by x.sort)
                            from public.rule_addons x where x.key = any (rr.addons)), '[]'::jsonb),
      'category', (select c.name from public.question_categories c where c.id = rr.category_id)));
  end if;

  if r.phase = 'rule' then
    res := res || jsonb_build_object(
      'lifelines', coalesce((select jsonb_agg(jsonb_build_object(
          'key', l.key, 'name', l.name, 'description', l.description, 'icon_path', l.icon_path,
          'needs_target', l.affects_others,
          'uses_left', l.uses_per_match - (select count(*) from public.room_answers ra
                                            where ra.room_id = room and ra.user_id = uid and ra.lifeline = l.key))
          order by l.sort)
        from public.lifelines l where public.game_lifeline_ok(r, rr, uid, l.key)), '[]'::jsonb),
      'my_lifeline', me.lifeline,
      'lifeline_opens_at', r.phase_started_at + public.game_ms(
          coalesce((select duration_ms from public.transition_screens where key = 'rule_draw' and enabled), 0)
          + public.setting_int('timer.rule_card_ms')));
  end if;

  if shown then
    select * into q from public.questions where id = coalesce(me.question_id, rr.question_id);
    select * into med from public.media where id = q.media_id;
    res := res || jsonb_build_object('question', jsonb_build_object(
      'prompt', q.prompt,
      'media', case when med.id is not null then jsonb_build_object(
                 'kind', med.kind, 'path', med.file_path, 'emoji', med.emoji_text, 'duration_ms', med.duration_ms) end,
      'memory', 'memory' = any (rr.addons),
      'opens_at', rr.opens_at,
      'deadline', rr.deadline + public.game_ms(coalesce(me.extra_ms, 0)),
      'pick_deadline', rr.pick_deadline,
      'options', (select coalesce(jsonb_agg(o), '[]'::jsonb)
                    from jsonb_array_elements(coalesce(me.options, rr.options)) o
                   where not (o ->> 'id') = any (coalesce(me.removed, '{}'))),
      'answer_count', (select count(*) from public.question_answers qa where qa.question_id = q.id and qa.is_correct)));

    res := res || jsonb_build_object('me', jsonb_build_object(
      'finished', coalesce(me.finished, false),
      'correct', coalesce(me.correct, false),
      'attempts', coalesce(me.attempts, 0),
      'wrong', coalesce(me.wrong, 0),
      'retry_available', me.lifeline = 'second_chance' and not me.retry_used,
      'choice', me.choice,
      'removed', to_jsonb(coalesce(me.removed, '{}')),
      'last_input', me.last_input,
      'found', coalesce((select jsonb_agg(jsonb_build_object('position', qa.position, 'text', qa.text) order by qa.position)
                           from public.question_answers qa where qa.question_id = me.question_id
                            and qa.position = any (me.found) and qa.is_correct), '[]'::jsonb),
      'order', to_jsonb(me.order_ids),
      'in_place', me.in_place,
      'fake', me.fake,
      'wrote_correct', coalesce(me.wrote_correct, false),
      'pick', me.pick,
      'lifeline', me.lifeline,
      'lifeline_target', me.lifeline_target,
      'hint', me.hint,
      'extra_ms', coalesce(me.extra_ms, 0),
      'frozen_until', me.frozen_until,
      'points', case when is_over then me.points end));

    -- Top ten with «أول إجابة صحيحة»: answers lock live for everyone.
    if rr.format_key = 'top_ten' and 'first_correct' = any (rr.addons) then
      res := res || jsonb_build_object('locked', coalesce((
        select jsonb_agg(jsonb_build_object('position', qa.position, 'text', qa.text,
                                            'user_id', a.user_id, 'name', names ->> a.user_id::text)
                         order by qa.position)
          from public.room_answers a
          cross join unnest(a.found) p
          join public.question_answers qa on qa.question_id = a.question_id and qa.position = p and qa.is_correct
         where a.room_id = room and a.round = r.round), '[]'::jsonb));
    end if;

    if r.phase = 'bluff_pick' or is_over and rr.format_key = 'bluff' then
      res := res || jsonb_build_object('pick_options', coalesce((
        select jsonb_agg(jsonb_build_object('key', o ->> 'key', 'text', o ->> 'text', 'mine',
                                            (o -> 'authors') ? uid::text))
          from jsonb_array_elements(rr.pick_options) o
         where not (o ->> 'key') = any (coalesce(me.removed, '{}'))), '[]'::jsonb));
    end if;
  end if;

  if is_over then
    res := res || jsonb_build_object('reveal', jsonb_build_object(
      'answers', coalesce((select jsonb_agg(jsonb_build_object('id', qa.id, 'position', qa.position, 'text', qa.text,
                                                               'correct', qa.is_correct) order by qa.position)
                             from public.question_answers qa where qa.question_id = rr.question_id), '[]'::jsonb),
      'bluff', case when rr.format_key = 'bluff' then (
          select jsonb_agg(jsonb_build_object(
              'key', o ->> 'key', 'text', o ->> 'text', 'correct', (o ->> 'correct')::boolean,
              'authors', (select coalesce(jsonb_agg(names ->> x), '[]'::jsonb) from jsonb_array_elements_text(o -> 'authors') x),
              'pickers', (select coalesce(jsonb_agg(names ->> a.user_id::text), '[]'::jsonb)
                            from public.room_answers a
                           where a.room_id = room and a.round = r.round and a.pick = o ->> 'key')))
            from jsonb_array_elements(rr.pick_options) o) end,
      'players', coalesce((select jsonb_agg(jsonb_build_object(
          'user_id', a.user_id, 'name', names ->> a.user_id::text, 'points', a.points,
          'correct', coalesce(a.correct or cardinality(a.found) > 0 or a.pick = 'c', false),
          'choice', a.choice, 'text', coalesce(a.last_input, a.fake),
          'found', to_jsonb(a.found), 'in_place', a.in_place, 'lifeline', a.lifeline,
          'swapped', a.question_id is distinct from rr.question_id)
          order by a.points desc, names ->> a.user_id::text)
        from public.room_answers a where a.room_id = room and a.round = r.round), '[]'::jsonb)));
  end if;

  if r.phase = 'finished' then
    res := res || jsonb_build_object('winner_ids', to_jsonb(r.leader_ids));
  end if;
  return res;
end;
$$;
revoke execute on function public.game_state(uuid) from public, anon;

-- ---------------------------------------------------------------------------
-- Cron backup: matches whose phones went quiet still move on.
-- ---------------------------------------------------------------------------
create or replace function public.rooms_tick()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  absent record;
  due record;
begin
  for absent in select room_id, user_id from public.room_players
                 where status = 'active'
                   and last_seen_at < now() - make_interval(secs => public.setting_int('timer.absence_kick_ms') / 1000.0) loop
    update public.room_players set status = 'left', left_at = now(), is_ready = false, team_leader = false
     where room_id = absent.room_id and user_id = absent.user_id;
    perform public.room_after_leave(absent.room_id, absent.user_id);
  end loop;

  for due in select id from public.rooms
              where status = 'waiting' and ready_deadline is not null and ready_deadline <= now() loop
    perform public.room_try_start(due.id);
  end loop;

  for due in select id from public.rooms
              where status = 'playing' and phase_deadline is not null and phase_deadline <= now() loop
    perform public.game_try_advance(due.id);
  end loop;

  update public.rooms rm set status = 'closed', finished_at = now()
   where rm.status = 'waiting'
     and rm.created_at < now() - make_interval(secs => public.setting_int('room.empty_close_ms') / 1000.0)
     and not exists (select 1 from public.room_players pl where pl.room_id = rm.id and pl.status = 'active');
end;
$$;
revoke execute on function public.rooms_tick() from public, anon, authenticated;
