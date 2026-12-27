-- New game mode: «لغز ترتيب الصورة» (picture_puzzle).
-- * 3×3 sliding puzzle (8 image tiles + 1 empty slot: value 8).
-- * Everyone races on the same shuffled image; fastest and fewest moves earn
--   the highest points. Teams are supported via team standings.
-- * Images live in their own table (public.puzzle_images) and storage bucket
--   (puzzle-images), managed from a dedicated section in the admin dashboard.
-- * Server-side truth: the server generates a guaranteed-solvable board and
--   replays the player's move sequence to verify every slide and the solution.

-- ---------------------------------------------------------------------------
-- 1. Puzzle images table & storage bucket
-- ---------------------------------------------------------------------------
create table public.puzzle_images (
  id          uuid primary key default gen_random_uuid(),
  title       jsonb not null check (title ? 'ar'),
  file_path   text not null check (length(btrim(file_path)) > 0),
  difficulty  int not null default 1 check (difficulty between 1 and 3),
  enabled     boolean not null default true,
  times_used  int not null default 0 check (times_used >= 0),
  sort        int not null default 0,
  created_by  uuid references auth.users (id) on delete set null default auth.uid(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
comment on table public.puzzle_images is 'Pictures used in the sliding puzzle mode (bucket: puzzle-images).';
create index puzzle_images_enabled_idx on public.puzzle_images (enabled, sort);

create trigger puzzle_images_updated_at before update on public.puzzle_images
  for each row execute function public.set_updated_at();
create trigger bump_config after insert or update or delete on public.puzzle_images
  for each statement execute function public.bump_config_version();
create trigger audit after insert or update or delete on public.puzzle_images
  for each row execute function public.audit_row();

alter table public.puzzle_images enable row level security;
create policy puzzle_images_select on public.puzzle_images for select to anon, authenticated
  using (enabled or public.has_permission('game.config') or public.has_permission('media.upload'));
create policy puzzle_images_insert on public.puzzle_images for insert to authenticated
  with check (public.has_permission('game.config') or public.has_permission('media.upload'));
create policy puzzle_images_update on public.puzzle_images for update to authenticated
  using (public.has_permission('game.config') or public.has_permission('media.upload'))
  with check (public.has_permission('game.config') or public.has_permission('media.upload'));
create policy puzzle_images_delete on public.puzzle_images for delete to authenticated
  using (public.has_permission('game.config') or public.has_permission('media.upload'));

insert into storage.buckets (id, name, public)
values ('puzzle-images', 'puzzle-images', true)
on conflict (id) do nothing;

create policy puzzle_images_bucket_write on storage.objects for insert to authenticated
  with check (bucket_id = 'puzzle-images'
    and (public.has_permission('game.config') or public.has_permission('media.upload')));
create policy puzzle_images_bucket_update on storage.objects for update to authenticated
  using (bucket_id = 'puzzle-images'
    and (public.has_permission('game.config') or public.has_permission('media.upload')));
create policy puzzle_images_bucket_delete on storage.objects for delete to authenticated
  using (bucket_id = 'puzzle-images'
    and (public.has_permission('game.config') or public.has_permission('media.upload')));

-- ---------------------------------------------------------------------------
-- 2. Round & answer columns for sliding puzzles
-- ---------------------------------------------------------------------------
alter table public.room_rounds
  add column puzzle_image_id uuid references public.puzzle_images (id) on delete set null,
  add column puzzle_board    int[],
  add column puzzle_size     int not null default 3 check (puzzle_size between 2 and 6);

alter table public.room_answers
  add column puzzle_moves      int[],
  add column puzzle_move_count int,
  add column puzzle_solved_ms  int;

-- ---------------------------------------------------------------------------
-- 3. Format, mode, components and palette colour
-- ---------------------------------------------------------------------------
insert into public.question_formats (key, name, params, sort) values
  ('sliding_puzzle', '{"ar": "لغز ترتيب الصورة"}',
     '{"grid_size": 3, "base_points": 10, "speed_bonus": [10, 7, 5, 3, 2, 1], "moves_bonus": [5, 3, 2, 1], "shuffle_moves": 24, "preview_ms": 3000, "max_moves": 2000}',
     60)
on conflict (key) do nothing;

insert into public.rule_compatibility (format_key, component_kind, component_key, allowed, note)
values
  ('sliding_puzzle', 'scoring', 'correct', true, '{}'::jsonb),
  ('sliding_puzzle', 'scoring', 'speed', false, '{"ar": "يُحتسب ترتيب السرعة والحركات تلقائياً"}'::jsonb),
  ('sliding_puzzle', 'addon', 'first_correct', false, '{}'::jsonb),
  ('sliding_puzzle', 'addon', 'memory', false, '{}'::jsonb)
on conflict do nothing;

insert into public.game_modes (
  key, name, description, delivery, team_delivery, rule_mode,
  separate_bank, creator_options, params, icon, how_steps, sort
) values (
  'picture_puzzle',
  '{"ar": "لغز ترتيب الصورة"}',
  '{"ar": "رتّب قطع الصورة المبعثرة بالانزلاق لتعود كما كانت. الأسرع والأقل حركات يحصد أعلى النقاط!"}',
  'all', 'all', 'fixed',
  true,
  '["question_time", "rounds", "max_players", "private", "teams"]',
  '{"grid_size": 3, "shuffle_moves": 24, "preview_ms": 3000}',
  'puzzle',
  '[{"ar": "تظهر صورة مقسّمة إلى شبكة 3×3 مع خانة واحدة فارغة."}, {"ar": "اضغط على أي قطعة مجاورة للخانة الفارغة لتحريكها."}, {"ar": "تسابق مع الجميع لإكمال الصورة قبل انتهاء الوقت."}, {"ar": "الأسرع في الحل والأقل حركات يحصدان أعلى النقاط."}]'::jsonb,
  40
)
on conflict (key) do nothing;

insert into public.mode_components (mode_id, component_kind, component_key, enabled, draw_weight)
select m.id, v.kind, v.key, true, 1
  from public.game_modes m
  cross join (values ('format', 'sliding_puzzle'), ('scoring', 'correct')) as v(kind, key)
 where m.key = 'picture_puzzle'
on conflict do nothing;

update public.theme_palettes
   set colors = jsonb_set(colors, '{modes,picture_puzzle}', '["#0FA968", "#56DF9E"]'::jsonb)
 where colors ? 'modes' and not (colors -> 'modes' ? 'picture_puzzle');

-- ---------------------------------------------------------------------------
-- 4. Sliding puzzle pure PostgreSQL helpers
-- ---------------------------------------------------------------------------
create or replace function public.game_puzzle_is_solvable(board int[], grid_size int default 3)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  n int := grid_size * grid_size;
  empty_val int := n - 1;
  inv int := 0;
  empty_idx int := 0;
  empty_row_from_bottom int;
  seen int[];
  i int;
  j int;
begin
  if grid_size < 2 or coalesce(array_length(board, 1), 0) <> n then
    return false;
  end if;
  select array_agg(distinct x order by x) into seen from unnest(board) x;
  if array_length(seen, 1) <> n or seen[1] <> 0 or seen[n] <> empty_val then
    return false;
  end if;
  for i in 1..n loop
    if board[i] = empty_val then
      empty_idx := i - 1;
    else
      for j in (i + 1)..n loop
        if board[j] <> empty_val and board[i] > board[j] then
          inv := inv + 1;
        end if;
      end loop;
    end if;
  end loop;
  if grid_size % 2 = 1 then
    return inv % 2 = 0;
  end if;
  empty_row_from_bottom := grid_size - (empty_idx / grid_size);
  return case when empty_row_from_bottom % 2 = 0 then inv % 2 = 1 else inv % 2 = 0 end;
end;
$$;
revoke execute on function public.game_puzzle_is_solvable(int[], int) from public, anon, authenticated;

create or replace function public.game_puzzle_shuffle(grid_size int default 3, steps int default 24)
returns int[]
language plpgsql
volatile
set search_path = ''
as $$
declare
  n int := grid_size * grid_size;
  empty_val int := n - 1;
  board int[];
  solved int[];
  empty_idx int := n - 1;
  prev_empty int := -1;
  er int;
  ec int;
  neighbors int[];
  candidates int[];
  pick int;
  tmp int;
  i int;
begin
  if grid_size < 2 then grid_size := 3; n := 9; empty_val := 8; empty_idx := 8; end if;
  solved := array(select g from generate_series(0, n - 1) g);
  board := solved;
  for i in 1..greatest(1, steps) loop
    er := empty_idx / grid_size;
    ec := empty_idx % grid_size;
    neighbors := '{}';
    if er > 0 then neighbors := neighbors || ((er - 1) * grid_size + ec); end if;
    if er < grid_size - 1 then neighbors := neighbors || ((er + 1) * grid_size + ec); end if;
    if ec > 0 then neighbors := neighbors || (er * grid_size + (ec - 1)); end if;
    if ec < grid_size - 1 then neighbors := neighbors || (er * grid_size + (ec + 1)); end if;
    candidates := array(select x from unnest(neighbors) x where x <> prev_empty);
    if coalesce(array_length(candidates, 1), 0) = 0 then
      candidates := neighbors;
    end if;
    pick := candidates[1 + floor(random() * array_length(candidates, 1))::int];
    tmp := board[pick + 1];
    board[pick + 1] := board[empty_idx + 1];
    board[empty_idx + 1] := tmp;
    prev_empty := empty_idx;
    empty_idx := pick;
  end loop;
  -- Never return an already-solved board.
  if board = solved then
    er := empty_idx / grid_size;
    ec := empty_idx % grid_size;
    pick := case when er > 0 then (er - 1) * grid_size + ec else (er + 1) * grid_size + ec end;
    tmp := board[pick + 1];
    board[pick + 1] := board[empty_idx + 1];
    board[empty_idx + 1] := tmp;
  end if;
  return board;
end;
$$;
revoke execute on function public.game_puzzle_shuffle(int, int) from public, anon, authenticated;

create or replace function public.game_puzzle_validate_moves(initial int[], moves int[], grid_size int default 3)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  n int := grid_size * grid_size;
  empty_val int := n - 1;
  solved int[] := array(select g from generate_series(0, n - 1) g);
  board int[] := initial;
  empty_idx int;
  m int;
  r1 int;
  c1 int;
  r2 int;
  c2 int;
  cnt int := coalesce(array_length(moves, 1), 0);
  i int;
begin
  if grid_size < 2 or coalesce(array_length(board, 1), 0) <> n then
    return jsonb_build_object('valid', false, 'solved', false, 'move_count', 0);
  end if;
  select g - 1 into empty_idx
    from generate_subscripts(board, 1) g
   where board[g] = empty_val
   limit 1;
  if empty_idx is null then
    return jsonb_build_object('valid', false, 'solved', false, 'move_count', 0);
  end if;
  if cnt > 0 then
    for i in 1..cnt loop
      m := moves[i];
      if m is null or m < 0 or m >= n or m = empty_idx then
        return jsonb_build_object('valid', false, 'solved', false, 'move_count', i);
      end if;
      r1 := m / grid_size; c1 := m % grid_size;
      r2 := empty_idx / grid_size; c2 := empty_idx % grid_size;
      if abs(r1 - r2) + abs(c1 - c2) <> 1 then
        return jsonb_build_object('valid', false, 'solved', false, 'move_count', i);
      end if;
      board[empty_idx + 1] := board[m + 1];
      board[m + 1] := empty_val;
      empty_idx := m;
    end loop;
  end if;
  return jsonb_build_object(
    'valid', true,
    'solved', board = solved,
    'move_count', cnt,
    'board', to_jsonb(board)
  );
end;
$$;
revoke execute on function public.game_puzzle_validate_moves(int[], int[], int) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Update create_room, room_categories, game_start, game_draw_round,
--    game_open_question, game_answer, game_score_round, game_state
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

  if opts ? 'categories' then
    groups := array(select jsonb_array_elements_text(coalesce(settings -> 'group_ids', '[]'))::uuid);
    if coalesce(array_length(groups, 1), 0) = 0 then perform public.room_error('no_groups'); end if;
    if exists (select 1 from unnest(groups) g
                where not exists (select 1 from public.question_groups q
                                   where q.id = g and q.enabled
                                     and q.mode_id is not distinct from (case when m.separate_bank then m.id end))) then
      perform public.room_error('bad_groups');
    end if;
  else
    groups := '{}';
  end if;

  if m.key = 'picture_puzzle'
     and not exists (select 1 from public.puzzle_images where enabled) then
    perform public.room_error('no_puzzle_images');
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

create or replace function public.room_categories(room uuid)
returns setof uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  m public.game_modes;
  board boolean;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  select * into m from public.game_modes where id = r.mode_id;
  if not (m.creator_options ? 'categories') then
    return;
  end if;
  board := m.delivery = 'board_turns';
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
  if m.delivery = 'board_turns' then
    perform public.game_board_start(room);
    return;
  end if;

  total := greatest(1, coalesce(r.rounds, public.setting_int('room.rounds_default')));

  if m.key = 'picture_puzzle' then
    delete from public.room_rounds where room_id = room;
    insert into public.room_rounds (room_id, round, format_key, scoring_key)
    select room, g, 'sliding_puzzle', 'correct' from generate_series(1, total) g;

    update public.room_players set phase_ready = null where room_id = room;
    update public.rooms
       set total_rounds = total, round = 0, leader_ids = '{}',
           phase = 'intro', phase_started_at = now(),
           phase_deadline = now() + public.game_ms(public.setting_int('timer.intro_ms'))
     where id = room;
    return;
  end if;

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
      cats := cats || null::uuid;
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

create or replace function public.game_draw_round(room uuid, rnd int)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  m public.game_modes;
  fp jsonb;
  cat uuid;
  fmt text;
  sc text;
  adds text[];
  need_media boolean;
  q uuid;
  pimg uuid;
  gsize int;
  shuf int;
  board int[];
begin
  select * into r from public.rooms where id = room;
  select * into m from public.game_modes where id = r.mode_id;

  if m.key = 'picture_puzzle' then
    -- Pick an enabled puzzle image not yet used in this match (repeat if fewer images than rounds).
    select pi.id into pimg
      from public.puzzle_images pi
     where pi.enabled
       and not exists (select 1 from public.room_rounds x
                        where x.room_id = room and x.puzzle_image_id = pi.id)
     order by random()
     limit 1;
    if pimg is null then
      select pi.id into pimg
        from public.puzzle_images pi
       where pi.enabled
       order by random()
       limit 1;
    end if;
    if pimg is null then return false; end if;
    fp := public.game_format_params(r.mode_id, 'sliding_puzzle');
    gsize := greatest(2, least(6, coalesce((fp ->> 'grid_size')::int, 3)));
    shuf := greatest(4, coalesce((fp ->> 'shuffle_moves')::int, 24));
    board := public.game_puzzle_shuffle(gsize, shuf);
    update public.room_rounds
       set category_id = null, question_id = null, format_key = 'sliding_puzzle',
           scoring_key = 'correct', addons = '{}', options = '[]'::jsonb, pick_options = '[]'::jsonb,
           puzzle_image_id = pimg, puzzle_board = board, puzzle_size = gsize,
           opens_at = null, deadline = null, pick_deadline = null, ended_at = null
     where room_id = room and round = rnd;
    update public.puzzle_images set times_used = times_used + 1 where id = pimg;
    return true;
  end if;

  select category_id into cat from public.room_rounds where room_id = room and round = rnd;

  if cat is null or not exists (select 1 from public.game_question_pool(room, cat, r.format_key, false)) then
    select qc.id into cat from public.question_categories qc
     where qc.group_id = any (r.group_ids) and qc.enabled
       and exists (select 1 from public.game_question_pool(room, qc.id, r.format_key, false))
     order by random() limit 1;
    if cat is null then return false; end if;
  end if;

  select f.key into fmt
    from public.mode_components c
    join public.question_formats f on f.key = c.component_key and f.enabled
   where c.mode_id = r.mode_id and c.component_kind = 'format' and c.enabled and c.draw_weight > 0
     and (r.format_key is null or f.key = r.format_key)
     and exists (select 1 from public.game_question_pool(room, cat, f.key, false))
   order by -ln(1 - random()) / c.draw_weight
   limit 1;
  if fmt is null then return false; end if;

  select s.key into sc
    from public.mode_components c
    join public.scoring_types s on s.key = c.component_key and s.enabled
   where c.mode_id = r.mode_id and c.component_kind = 'scoring' and c.enabled and c.draw_weight > 0
     and coalesce((select rc.allowed from public.rule_compatibility rc
                    where rc.format_key = fmt and rc.component_kind = 'scoring' and rc.component_key = s.key), true)
   order by -ln(1 - random()) / c.draw_weight
   limit 1;
  sc := coalesce(sc, 'correct');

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

create or replace function public.game_open_question(room uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.rooms;
  rr public.room_rounds;
  fp jsonb;
  show_ms int := 0;
  opens timestamptz;
  ends timestamptz;
  max_extra int;
  teams int[];
  n int;
  k int;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  fp := public.game_format_params(r.mode_id, rr.format_key);
  select coalesce(max((a.params ->> 'show_ms')::int), 0) into show_ms
    from public.rule_addons a where a.key = any (rr.addons) and a.params ? 'show_ms';
  show_ms := show_ms + coalesce((fp ->> 'read_ms')::int, 0);
  if rr.format_key = 'sliding_puzzle' then
    show_ms := show_ms + coalesce((fp ->> 'preview_ms')::int, 0);
  end if;
  opens := now() + public.game_ms(show_ms);
  ends := opens + public.game_ms(r.question_time_ms);
  update public.room_rounds set opens_at = opens, deadline = ends where room_id = room and round = r.round;

  if public.game_turn_based(room) then
    teams := array(select distinct p.team from public.room_players p
                    where p.room_id = room and p.status = 'active' and p.team is not null order by 1);
    n := coalesce(array_length(teams, 1), 0);
    if n > 0 then
      if r.round = 1 then
        k := floor(random() * n)::int;
      else
        select coalesce(array_position(teams, x.team_order[1]) - 1, 0) + r.round - 1 into k
          from public.room_rounds x where x.room_id = room and x.round = 1;
      end if;
      update public.room_rounds
         set team_order = array(select teams[1 + ((coalesce(k, 0) + i) % n)] from generate_series(0, n - 1) i),
             turn = 1
       where room_id = room and round = r.round;
    end if;
  end if;

  insert into public.room_answers (room_id, round, user_id, question_id)
  select room, r.round, p.user_id, rr.question_id
    from public.room_players p where p.room_id = room and p.status = 'active'
  on conflict do nothing;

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
  picked text;
  turn_based boolean;
  my_team int;
  locking boolean;
  moves int[];
  max_moves int;
  pz jsonb;
  solved_ms int;
begin
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select * into a from public.room_answers where room_id = room and round = r.round and user_id = uid for update;
  if not found then perform public.room_error('wrong_phase'); end if;
  fp := public.game_format_params(r.mode_id, rr.format_key);

  if r.phase = 'bluff_pick' then
    if now() > rr.pick_deadline + public.game_ms(public.setting_int('timer.answer_grace_ms')) then
      perform public.room_error('too_late');
    end if;
    if a.wrote_correct then perform public.room_error('cannot_pick'); end if;
    if a.pick is not null then perform public.room_error('already_answered'); end if;
    select o ->> 'key' into picked
      from jsonb_array_elements(rr.pick_options) o
     where public.game_pick_key(rr.pick_salt, o ->> 'key') = answer ->> 'pick'
       and not (o ->> 'key') = any (a.removed);
    if picked is null then
      perform public.room_error('bad_answer');
    end if;
    if a.fake_norm is not null and picked = left(md5(a.fake_norm), 10) then
      perform public.room_error('own_fake');
    end if;
    update public.room_answers set pick = picked, picked_at = now()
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
  if public.game_is_board(room) then
    if public.game_side_of(room, uid) is distinct from rr.sides[rr.turn] then
      perform public.room_error('not_your_turn');
    end if;
    if r.teams_enabled and uid is distinct from public.game_team_leader(room, rr.sides[rr.turn]::int) then
      perform public.room_error('leader_answers');
    end if;
    if exists (select 1 from public.room_answers o
                where o.room_id = room and o.round = r.round and o.finished
                  and public.game_side_of(room, o.user_id) = rr.sides[rr.turn]) then
      perform public.room_error('already_answered');
    end if;
  end if;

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
      locking := 'first_correct' = any (rr.addons) or coalesce((fp ->> 'lock')::boolean, false);
      turn_based := public.game_turn_based(room);
      if turn_based then
        select team into my_team from public.room_players where room_id = room and user_id = uid;
        if my_team is distinct from rr.team_order[rr.turn] then perform public.room_error('not_your_turn'); end if;
        if public.game_team_used(room, my_team) >= public.game_team_attempts(room) then
          perform public.room_error('no_attempts');
        end if;
      end if;
      select count(*) into total_answers from public.question_answers where question_id = a.question_id and is_correct;
      select * into mt from public.match_answer(a.question_id, answer ->> 'text');
      pos := case when coalesce(mt.matched, false) then mt.answer_position end;
      if pos is not null and pos = any (a.found) then
        return jsonb_build_object('result', 'repeat', 'position', pos, 'answer', mt.answer_text);
      end if;
      if turn_based and pos is not null
         and exists (select 1 from public.room_answers o
                       join public.room_players op on op.room_id = o.room_id and op.user_id = o.user_id
                      where o.room_id = room and o.round = r.round and o.user_id <> uid
                        and op.team = my_team and pos = any (o.found)) then
        if coalesce((fp ->> 'team_duplicate_costs_attempt')::boolean, false) then
          update public.room_answers set attempts = attempts + 1, last_input = answer ->> 'text'
           where room_id = room and round = r.round and user_id = uid;
          perform public.game_try_advance(room);
        end if;
        return jsonb_build_object('result', 'repeat', 'position', pos, 'answer', mt.answer_text);
      end if;
      if pos is not null and locking
         and exists (select 1 from public.room_answers o
                      where o.room_id = room and o.round = r.round and o.user_id <> uid and pos = any (o.found)) then
        return jsonb_build_object('result', 'locked', 'position', pos, 'answer', mt.answer_text);
      end if;
      update public.room_answers ra
         set last_input = answer ->> 'text',
             attempts = ra.attempts + 1,
             wrong = ra.wrong + case when pos is null then 1 else 0 end,
             found = case when pos is null then ra.found else ra.found || pos end,
             correct = ra.correct or pos is not null,
             answered_at = case when pos is not null and ra.answered_at is null then now() else ra.answered_at end,
             finished = not turn_based
                        and ((case when coalesce((fp ->> 'count_wrong_only')::boolean, false)
                                   then ra.wrong + case when pos is null then 1 else 0 end
                                   else ra.attempts + 1 end) >= coalesce((fp ->> 'attempts')::int, 3)
                             or cardinality(ra.found) + case when pos is null then 0 else 1 end >= total_answers)
       where ra.room_id = room and ra.round = r.round and ra.user_id = uid;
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

    when 'sliding_puzzle' then
      if jsonb_typeof(answer -> 'moves') <> 'array' then perform public.room_error('bad_answer'); end if;
      max_moves := greatest(10, coalesce((fp ->> 'max_moves')::int, 2000));
      if jsonb_array_length(answer -> 'moves') > max_moves then perform public.room_error('bad_answer'); end if;
      moves := array(select (e)::int from jsonb_array_elements_text(answer -> 'moves') e);
      pz := public.game_puzzle_validate_moves(rr.puzzle_board, moves, rr.puzzle_size);
      if not coalesce((pz ->> 'valid')::boolean, false) or not coalesce((pz ->> 'solved')::boolean, false) then
        perform public.room_error('bad_answer');
      end if;
      solved_ms := greatest(0, floor(extract(epoch from (now() - rr.opens_at)) * 1000)::int);
      update public.room_answers
         set puzzle_moves = moves,
             puzzle_move_count = (pz ->> 'move_count')::int,
             puzzle_solved_ms = solved_ms,
             attempts = (pz ->> 'move_count')::int,
             correct = true,
             finished = true,
             answered_at = now()
       where room_id = room and round = r.round and user_id = uid;
      result := jsonb_build_object(
        'result', 'correct',
        'moves', (pz ->> 'move_count')::int,
        'solved_ms', solved_ms
      );

    else
      perform public.room_error('bad_answer');
  end case;

  perform public.game_try_advance(room);
  return result;
end;
$$;
revoke execute on function public.game_answer(uuid, jsonb) from public, anon;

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
  speed_bonus_tbl jsonb;
  moves_bonus_tbl jsonb;
  s_bonus int;
  m_bonus int;
begin
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  if rr.ended_at is not null then return; end if;
  select * into m from public.game_modes where id = r.mode_id;
  fp := public.game_format_params(r.mode_id, rr.format_key);
  select params into sp from public.scoring_types where key = 'speed';
  speed := rr.scoring_key = 'speed';
  first_on := 'first_correct' = any (rr.addons);
  select coalesce((params ->> 'bonus')::int, 0) into first_bonus from public.rule_addons where key = 'first_correct';
  if 'memory' = any (rr.addons) then
    select coalesce((params ->> 'bonus_per_correct')::int, 0) into mem_bonus from public.rule_addons where key = 'memory';
  end if;
  mult_formats := array(select jsonb_array_elements_text(coalesce(sp -> 'multiplier_formats', '[]')));
  rank_points := case when r.teams_enabled and fp ? 'team_rank_points' then fp -> 'team_rank_points'
                      else coalesce(fp -> 'rank_points', '[]') end;
  speed_bonus_tbl := coalesce(fp -> 'speed_bonus', '[]'::jsonb);
  moves_bonus_tbl := coalesce(fp -> 'moves_bonus', '[]'::jsonb);

  select min(answered_at) into first_at from public.room_answers
   where room_id = room and round = r.round and correct;

  for a in
    select x.*,
           rank() over (partition by x.qualifies order by x.t) as spd,
           rank() over (partition by x.qualifies order by coalesce(x.puzzle_move_count, 2147483647)) as mv_rank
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
    if rr.format_key = 'sliding_puzzle' then
      if a.correct then
        base := coalesce((fp ->> 'base_points')::int, 10);
        s_bonus := coalesce((speed_bonus_tbl ->> (a.spd - 1)::int)::int, 0);
        m_bonus := coalesce((moves_bonus_tbl ->> (a.mv_rank - 1)::int)::int, 0);
        pts := base + s_bonus + m_bonus;
        units := 1;
      else
        pts := 0;
      end if;
      if a.lifeline = 'double' then
        pts := pts * coalesce((select (params ->> 'multiplier')::numeric from public.lifelines where key = 'double'), 2);
      end if;
      update public.room_answers set points = round(pts)::int, scored = true
       where room_id = room and round = r.round and user_id = a.user_id;
      if a.attempts > 0 or a.correct then
        update public.player_stats
           set answers_total = answers_total + 1,
               answers_correct = answers_correct + case when a.qualifies then 1 else 0 end,
               updated_at = now()
         where user_id = a.user_id;
      end if;
      continue;
    end if;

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

    if rr.board_points is not null then
      items := jsonb_array_length(coalesce(a.options, rr.options));
      base := case
        when rr.format_key = 'order' then round(rr.board_points * a.in_place::numeric / greatest(items, 1))
        when a.qualifies then rr.board_points
        else 0 end;
    end if;

    if first_on and rr.format_key <> 'top_ten' then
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

    if a.attempts > 0 or a.choice is not null or a.order_ids is not null or a.fake is not null or a.pick is not null then
      if a.question_id is not null then
        perform public.game_count_question(a.question_id, 0, 1, case when a.qualifies then 1 else 0 end);
      end if;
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
  pimg public.puzzle_images;
  fp jsonb;
  ready_key text;
  shown boolean;
  is_over boolean;
  res jsonb;
  names jsonb;
  live boolean;
begin
  if not public.room_member(room) then raise exception 'not a member' using errcode = '42501'; end if;
  select * into r from public.rooms where id = room;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select * into me from public.room_answers where room_id = room and round = r.round and user_id = uid;
  ready_key := r.round || ':' || r.phase;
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
    'i_am_ready', (select phase_ready = ready_key from public.room_players where room_id = room and user_id = uid),
    'transitions', case when r.phase = 'transition' then coalesce((
        select jsonb_agg(jsonb_build_object('key', t.key, 'text_key', t.text_key, 'duration_ms', t.duration_ms,
                                            'animation', t.animation, 'sound_key', t.sound_key) order by t.sort)
          from public.transition_screens t where t.key = any (public.game_transition_keys(r.round, r.total_rounds))),
        '[]'::jsonb) end,
    'players', coalesce((select jsonb_agg(jsonb_build_object(
        'user_id', p.user_id, 'name', p.display_name, 'avatar_id', p.avatar_id, 'team', p.team,
        'ready', p.phase_ready = ready_key,
        'votes', public.game_ready_voter(room, p.user_id),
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

  if rr.room_id is not null and r.phase not in ('intro', 'transition', 'board') then
    res := res || jsonb_build_object('rule', jsonb_build_object(
      'format', (select jsonb_build_object('key', f.key, 'name', f.name, 'params', public.game_format_params(r.mode_id, f.key))
                   from public.question_formats f where f.key = rr.format_key),
      'scoring', (select jsonb_build_object('key', s.key, 'name', s.name)
                    from public.scoring_types s where s.key = rr.scoring_key),
      'addons', coalesce((select jsonb_agg(jsonb_build_object('key', x.key, 'name', x.name, 'params', x.params)
                                            order by x.sort)
                            from public.rule_addons x where x.key = any (rr.addons)), '[]'::jsonb),
      'team_attempts', case when public.game_turn_based(room) then public.game_team_attempts(room) end,
      'category', (select c.name from public.question_categories c where c.id = rr.category_id)));
  end if;

  if public.game_is_board(room) then
    res := res || jsonb_build_object('board', jsonb_build_object(
      'categories', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by b.col)
                                from (select distinct category_id, col from public.room_board where room_id = room) b
                                join public.question_categories c on c.id = b.category_id), '[]'::jsonb),
      'levels', coalesce((select jsonb_agg(jsonb_build_object('level', x.level, 'points', x.points) order by x.level)
                            from (select distinct level, points from public.room_board where room_id = room) x), '[]'::jsonb),
      'per_level', coalesce((select max(b.slot) from public.room_board b where b.room_id = room), 1),
      'cells', coalesce((select jsonb_agg(jsonb_build_object(
                             'category_id', b.category_id, 'level', b.level, 'slot', b.slot,
                             'points', b.points, 'state', b.state, 'winner', b.winner,
                             'current', b.round is not null and b.round = r.round)
                           order by b.col, b.level, b.slot)
                           from public.room_board b where b.room_id = room), '[]'::jsonb)));
    if r.phase = 'board' and r.lifelines then
      res := res || jsonb_build_object(
        'lifeline_uses_left', public.room_lifeline_uses_left(r, uid),
        'board_lifelines', coalesce((
          select jsonb_agg(jsonb_build_object(
              'key', l.key, 'name', l.name, 'description', l.description, 'needs_target', l.affects_others,
              'uses_left', greatest(0, l.uses_per_match - (select count(*) from public.room_answers ra
                                                            where ra.room_id = room and ra.user_id = uid
                                                              and ra.lifeline = l.key)))
              order by l.sort)
            from public.lifelines l
            join public.mode_components c on c.component_key = l.key and c.component_kind = 'lifeline'
                                         and c.mode_id = r.mode_id and c.enabled
           where l.enabled and (r.lifeline_keys is null or l.key = any (r.lifeline_keys))), '[]'::jsonb));
    end if;
    if rr.room_id is not null and cardinality(rr.sides) > 0 and r.phase <> 'finished' then
      res := res || jsonb_build_object('side', jsonb_build_object(
        'key', rr.sides[greatest(rr.turn, 1)],
        'team', case when r.teams_enabled then rr.sides[greatest(rr.turn, 1)]::int end,
        'user_id', case when not r.teams_enabled then rr.sides[greatest(rr.turn, 1)] end,
        'name', case when not r.teams_enabled then names ->> rr.sides[greatest(rr.turn, 1)] end,
        'leader_id', case when r.teams_enabled then public.game_team_leader(room, rr.sides[greatest(rr.turn, 1)]::int) end,
        'leader_name', case when r.teams_enabled
                         then names ->> public.game_team_leader(room, rr.sides[greatest(rr.turn, 1)]::int)::text end,
        'transfer', rr.turn > 1,
        'points', rr.board_points,
        'level', rr.board_level));
    end if;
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
      'lifeline_uses_left', public.room_lifeline_uses_left(r, uid),
      'lifelines_off', case when r.lifelines then coalesce((
        select jsonb_agg(jsonb_build_object('key', l.key, 'name', l.name, 'description', l.description, 'uses_left', 0)
                         order by l.sort)
          from public.lifelines l
          join public.mode_components c on c.component_key = l.key and c.component_kind = 'lifeline'
                                       and c.mode_id = r.mode_id and c.enabled
         where l.enabled and (r.lifeline_keys is null or l.key = any (r.lifeline_keys))
           and not public.game_lifeline_ok(r, rr, uid, l.key)), '[]'::jsonb) else '[]'::jsonb end,
      'lifeline_opens_at', r.phase_started_at + public.game_ms(
          coalesce((select duration_ms from public.transition_screens where key = 'rule_draw' and enabled), 0)
          + public.setting_int('timer.rule_card_ms')));
  end if;

  if shown then
    if rr.format_key = 'sliding_puzzle' then
      select * into pimg from public.puzzle_images where id = rr.puzzle_image_id;
      fp := public.game_format_params(r.mode_id, 'sliding_puzzle');
      res := res || jsonb_build_object('question', jsonb_build_object(
        'prompt', coalesce(pimg.title ->> 'ar', ''),
        'media', null,
        'memory', false,
        'opens_at', rr.opens_at,
        'deadline', rr.deadline + public.game_ms(coalesce(me.extra_ms, 0)),
        'pick_deadline', null,
        'options', '[]'::jsonb,
        'answer_count', 0,
        'puzzle', jsonb_build_object(
          'image_id', pimg.id,
          'title', coalesce(pimg.title, '{}'::jsonb),
          'path', pimg.file_path,
          'size', rr.puzzle_size,
          'initial_board', to_jsonb(coalesce(rr.puzzle_board, '{}'::int[])),
          'preview_ms', coalesce((fp ->> 'preview_ms')::int, 3000)
        )));
    else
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
        'options', (select coalesce(jsonb_agg(case when (o ->> 'id') = any (coalesce(me.removed, '{}'))
                                                   then o || '{"removed": true}'::jsonb else o end), '[]'::jsonb)
                      from jsonb_array_elements(coalesce(me.options, rr.options)) o),
        'answer_count', (select count(*) from public.question_answers qa where qa.question_id = q.id and qa.is_correct)));
    end if;

    res := res || jsonb_build_object('me', jsonb_build_object(
      'finished', coalesce(me.finished, false),
      'correct', coalesce(me.correct, false),
      'attempts', coalesce(me.attempts, 0),
      'wrong', coalesce(me.wrong, 0),
      'retry_available', me.lifeline = 'second_chance' and not me.retry_used,
      'choice', me.choice,
      'removed', case when rr.format_key = 'bluff'
        then to_jsonb(array(select public.game_pick_key(rr.pick_salt, x) from unnest(me.removed) x))
        else to_jsonb(coalesce(me.removed, '{}')) end,
      'last_input', me.last_input,
      'found', coalesce((select jsonb_agg(jsonb_build_object('position', qa.position, 'text', qa.text) order by qa.position)
                           from public.question_answers qa where qa.question_id = me.question_id
                            and qa.position = any (me.found) and qa.is_correct), '[]'::jsonb),
      'order', to_jsonb(me.order_ids),
      'in_place', me.in_place,
      'fake', me.fake,
      'wrote_correct', coalesce(me.wrote_correct, false),
      'pick', public.game_pick_key(rr.pick_salt, me.pick),
      'lifeline', me.lifeline,
      'lifeline_target', me.lifeline_target,
      'hint', me.hint,
      'extra_ms', coalesce(me.extra_ms, 0),
      'frozen_until', me.frozen_until,
      'puzzle_move_count', me.puzzle_move_count,
      'puzzle_solved_ms', me.puzzle_solved_ms,
      'points', case when is_over then me.points end));

    if rr.format_key = 'top_ten' and public.game_top_ten_locks(room) then
      live := coalesce((public.game_format_params(r.mode_id, 'top_ten') ->> 'live_reveal')::boolean, true);
      res := res || jsonb_build_object('locked', coalesce((
        select jsonb_agg(jsonb_build_object('position', qa.position,
                                            'text', case when live or is_over or a.user_id = uid then qa.text end,
                                            'user_id', a.user_id, 'name', names ->> a.user_id::text,
                                            'team', (select tp.team from public.room_players tp
                                                      where tp.room_id = room and tp.user_id = a.user_id))
                         order by qa.position)
          from public.room_answers a
          cross join unnest(a.found) p
          join public.question_answers qa on qa.question_id = a.question_id and qa.position = p and qa.is_correct
         where a.room_id = room and a.round = r.round), '[]'::jsonb));
    end if;

    if public.game_turn_based(room) and cardinality(rr.team_order) > 0 then
      res := res || jsonb_build_object('turn', jsonb_build_object(
        'team', rr.team_order[rr.turn],
        'index', rr.turn,
        'count', cardinality(rr.team_order),
        'attempts', public.game_team_attempts(room),
        'attempts_left', greatest(0, public.game_team_attempts(room)
                                     - public.game_team_used(room, rr.team_order[rr.turn]))));
    end if;

    if r.phase = 'bluff_pick' or is_over and rr.format_key = 'bluff' then
      res := res || jsonb_build_object('pick_options', coalesce((
        select jsonb_agg(jsonb_build_object(
            'key', public.game_pick_key(rr.pick_salt, o ->> 'key'), 'text', o ->> 'text',
            'mine', (o -> 'authors') ? uid::text,
            'removed', (o ->> 'key') = any (coalesce(me.removed, '{}'))))
          from jsonb_array_elements(rr.pick_options) o), '[]'::jsonb));
    end if;
  end if;

  if is_over then
    res := res || jsonb_build_object('reveal', jsonb_build_object(
      'answers', case when rr.format_key = 'sliding_puzzle' then '[]'::jsonb else coalesce((
          select jsonb_agg(jsonb_build_object('id', qa.id, 'position', qa.position, 'text', qa.text,
                                              'correct', qa.is_correct) order by qa.position)
            from public.question_answers qa where qa.question_id = coalesce(me.question_id, rr.question_id)), '[]'::jsonb) end,
      'bluff', case when rr.format_key = 'bluff' then (
          select jsonb_agg(jsonb_build_object(
              'key', public.game_pick_key(rr.pick_salt, o ->> 'key'),
              'text', o ->> 'text', 'correct', (o ->> 'correct')::boolean,
              'author_ids', o -> 'authors',
              'picker_ids', (select coalesce(jsonb_agg(a.user_id), '[]'::jsonb)
                               from public.room_answers a
                              where a.room_id = room and a.round = r.round and a.pick = o ->> 'key'),
              'authors', (select coalesce(jsonb_agg(names ->> x), '[]'::jsonb) from jsonb_array_elements_text(o -> 'authors') x),
              'pickers', (select coalesce(jsonb_agg(names ->> a.user_id::text), '[]'::jsonb)
                            from public.room_answers a
                           where a.room_id = room and a.round = r.round and a.pick = o ->> 'key')))
            from jsonb_array_elements(rr.pick_options) o) end,
      'players', coalesce((select jsonb_agg(jsonb_build_object(
          'user_id', a.user_id, 'name', names ->> a.user_id::text, 'points', a.points,
          'correct', coalesce(a.correct or cardinality(a.found) > 0 or a.pick = 'c', false),
          'choice', a.choice,
          'choice_text', (select qa.text from public.question_answers qa where qa.id = a.choice),
          'text', coalesce(a.last_input, a.fake),
          'found', to_jsonb(a.found), 'in_place', a.in_place, 'lifeline', a.lifeline,
          'lifeline_name', (select l.name from public.lifelines l where l.key = a.lifeline),
          'swapped', rr.format_key <> 'sliding_puzzle' and a.question_id is distinct from rr.question_id,
          'puzzle_move_count', a.puzzle_move_count,
          'puzzle_solved_ms', a.puzzle_solved_ms)
          order by a.points desc, coalesce(a.puzzle_solved_ms, 2147483647), coalesce(a.puzzle_move_count, 2147483647), names ->> a.user_id::text)
        from public.room_answers a where a.room_id = room and a.round = r.round), '[]'::jsonb)));
  end if;

  if r.phase = 'finished' then
    res := res || jsonb_build_object('winner_ids', to_jsonb(r.leader_ids));
  end if;
  return res;
end;
$$;
revoke execute on function public.game_state(uuid) from public, anon;
