-- Step 23 review (owner's notes):
-- * Solo or teams, and how many teams, are chosen on the create page:
--   create_room takes settings.teams and settings.team_count.
-- * A mode's full page gets more from the dashboard: a picture and «كيف
--   تلعب» steps.
-- * Look settings: the colour of a picked answer (yellow by default; the
--   right answer stays green on the reveal), the bottom bar button colour,
--   and the icon of each place in the bar.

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
grant execute on function public.create_room(text, jsonb) to authenticated;

alter table public.game_modes
  add column cover_path text,
  add column how_steps jsonb not null default '[]'
    check (jsonb_typeof(how_steps) = 'array');
comment on column public.game_modes.cover_path is 'Picture on the mode''s full page (app-assets/modes/...).';
comment on column public.game_modes.how_steps is 'Steps of «كيف تلعب»: [{"ar": "..."}], in order.';

-- Mode pictures: whoever sets up the game modes may upload them.
create policy app_assets_modes_write on storage.objects for insert to authenticated
  with check (bucket_id = 'app-assets' and name like 'modes/%' and public.has_permission('game.config'));
create policy app_assets_modes_update on storage.objects for update to authenticated
  using (bucket_id = 'app-assets' and name like 'modes/%' and public.has_permission('game.config'));
create policy app_assets_modes_delete on storage.objects for delete to authenticated
  using (bucket_id = 'app-assets' and name like 'modes/%' and public.has_permission('game.config'));

insert into public.app_settings (key, value, value_type, section, description, is_public, input, choices) values
  ('theme.picked_color', '"#ffd23f"', 'text', 'theme',
   '{"ar": "لون الإجابة التي يختارها اللاعب (الجواب الصحيح يبقى أخضر في صفحة الإجابات)"}', true, 'color', null),
  ('theme.nav_button_color', '""', 'text', 'theme',
   '{"ar": "لون الزر الدائري للمكان المختار في الشريط السفلي (فارغ = لون الزر الرئيسي)"}', true, 'color', null),
  ('theme.nav_icon_account', '"person"', 'text', 'theme', '{"ar": "أيقونة «حسابي» في الشريط السفلي"}', true, 'select', '[{"value":"person","label":{"ar":"شخص"}},{"value":"face","label":{"ar":"وجه"}},{"value":"star","label":{"ar":"نجمة"}},{"value":"grid","label":{"ar":"مربعات"}},{"value":"door","label":{"ar":"باب"}},{"value":"home","label":{"ar":"بيت"}},{"value":"gamepad","label":{"ar":"يد تحكم"}},{"value":"trophy","label":{"ar":"كأس"}},{"value":"bolt","label":{"ar":"برق"}},{"value":"puzzle","label":{"ar":"قطعة أحجية"}},{"value":"chat","label":{"ar":"فقاعة محادثة"}},{"value":"forum","label":{"ar":"فقاعتان"}},{"value":"megaphone","label":{"ar":"مكبّر صوت"}},{"value":"news","label":{"ar":"جريدة"}},{"value":"bell","label":{"ar":"جرس"}}]'::jsonb),
  ('theme.nav_icon_rooms', '"door"', 'text', 'theme', '{"ar": "أيقونة «الغرف» في الشريط السفلي"}', true, 'select', '[{"value":"person","label":{"ar":"شخص"}},{"value":"face","label":{"ar":"وجه"}},{"value":"star","label":{"ar":"نجمة"}},{"value":"grid","label":{"ar":"مربعات"}},{"value":"door","label":{"ar":"باب"}},{"value":"home","label":{"ar":"بيت"}},{"value":"gamepad","label":{"ar":"يد تحكم"}},{"value":"trophy","label":{"ar":"كأس"}},{"value":"bolt","label":{"ar":"برق"}},{"value":"puzzle","label":{"ar":"قطعة أحجية"}},{"value":"chat","label":{"ar":"فقاعة محادثة"}},{"value":"forum","label":{"ar":"فقاعتان"}},{"value":"megaphone","label":{"ar":"مكبّر صوت"}},{"value":"news","label":{"ar":"جريدة"}},{"value":"bell","label":{"ar":"جرس"}}]'::jsonb),
  ('theme.nav_icon_modes', '"gamepad"', 'text', 'theme', '{"ar": "أيقونة «أنماط اللعب» في الشريط السفلي"}', true, 'select', '[{"value":"person","label":{"ar":"شخص"}},{"value":"face","label":{"ar":"وجه"}},{"value":"star","label":{"ar":"نجمة"}},{"value":"grid","label":{"ar":"مربعات"}},{"value":"door","label":{"ar":"باب"}},{"value":"home","label":{"ar":"بيت"}},{"value":"gamepad","label":{"ar":"يد تحكم"}},{"value":"trophy","label":{"ar":"كأس"}},{"value":"bolt","label":{"ar":"برق"}},{"value":"puzzle","label":{"ar":"قطعة أحجية"}},{"value":"chat","label":{"ar":"فقاعة محادثة"}},{"value":"forum","label":{"ar":"فقاعتان"}},{"value":"megaphone","label":{"ar":"مكبّر صوت"}},{"value":"news","label":{"ar":"جريدة"}},{"value":"bell","label":{"ar":"جرس"}}]'::jsonb),
  ('theme.nav_icon_chat', '"forum"', 'text', 'theme', '{"ar": "أيقونة «المحادثة» في الشريط السفلي"}', true, 'select', '[{"value":"person","label":{"ar":"شخص"}},{"value":"face","label":{"ar":"وجه"}},{"value":"star","label":{"ar":"نجمة"}},{"value":"grid","label":{"ar":"مربعات"}},{"value":"door","label":{"ar":"باب"}},{"value":"home","label":{"ar":"بيت"}},{"value":"gamepad","label":{"ar":"يد تحكم"}},{"value":"trophy","label":{"ar":"كأس"}},{"value":"bolt","label":{"ar":"برق"}},{"value":"puzzle","label":{"ar":"قطعة أحجية"}},{"value":"chat","label":{"ar":"فقاعة محادثة"}},{"value":"forum","label":{"ar":"فقاعتان"}},{"value":"megaphone","label":{"ar":"مكبّر صوت"}},{"value":"news","label":{"ar":"جريدة"}},{"value":"bell","label":{"ar":"جرس"}}]'::jsonb),
  ('theme.nav_icon_news', '"megaphone"', 'text', 'theme', '{"ar": "أيقونة «الأخبار» في الشريط السفلي"}', true, 'select', '[{"value":"person","label":{"ar":"شخص"}},{"value":"face","label":{"ar":"وجه"}},{"value":"star","label":{"ar":"نجمة"}},{"value":"grid","label":{"ar":"مربعات"}},{"value":"door","label":{"ar":"باب"}},{"value":"home","label":{"ar":"بيت"}},{"value":"gamepad","label":{"ar":"يد تحكم"}},{"value":"trophy","label":{"ar":"كأس"}},{"value":"bolt","label":{"ar":"برق"}},{"value":"puzzle","label":{"ar":"قطعة أحجية"}},{"value":"chat","label":{"ar":"فقاعة محادثة"}},{"value":"forum","label":{"ar":"فقاعتان"}},{"value":"megaphone","label":{"ar":"مكبّر صوت"}},{"value":"news","label":{"ar":"جريدة"}},{"value":"bell","label":{"ar":"جرس"}}]'::jsonb)
on conflict (key) do nothing;
