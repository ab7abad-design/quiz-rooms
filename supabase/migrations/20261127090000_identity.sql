-- Step 23, batch B5: the look, controlled from the dashboard.
--
-- * Settings get an input hint: a dropdown (select), several choices
--   (multi) or a colour, with their choices, so the dashboard shows lists
--   instead of typed values. Dynamic choices come from a table (choices_from).
-- * Colour palettes (choose one, add more), background tile opacity, the
--   gold tier's word, icon and colour, podium colours, team names and colours.
-- * The quiz-bot character: colours, faces and extras (free or gold),
--   the big picture of the character page, its tabs and the dice.
-- * Texts: a colour and a hide switch per text. Game modes: an icon and a
--   colour.

-- ---------------------------------------------------------------------------
-- Settings: input hints and choices
-- ---------------------------------------------------------------------------
alter table public.app_settings
  add column input text check (input is null or input in ('select', 'multi', 'color')),
  add column choices jsonb check (choices is null or jsonb_typeof(choices) = 'array'),
  add column choices_from text check (choices_from is null or choices_from in
    ('tiers', 'tier_features', 'palettes', 'part_color', 'part_face', 'part_extra'));

update public.app_settings set input = 'multi', choices = '[
  {"value": "matches", "label": {"ar": "عدد المباريات"}},
  {"value": "wins", "label": {"ar": "الانتصارات"}},
  {"value": "correct_pct", "label": {"ar": "نسبة الإجابات الصحيحة"}},
  {"value": "best_mode", "label": {"ar": "أفضل نمط"}},
  {"value": "best_category", "label": {"ar": "أفضل فئة"}}]'::jsonb
 where key = 'account.visible_stats';
update public.app_settings set input = 'multi', choices_from = 'tiers' where key = 'ads.audiences';
update public.app_settings set input = 'multi', choices = '[
  {"value": "create_room", "label": {"ar": "صفحة إنشاء الغرفة"}},
  {"value": "upgrade", "label": {"ar": "عند الوصول لحد المستوى"}},
  {"value": "account", "label": {"ar": "صفحة حسابي"}}]'::jsonb
 where key = 'ads.placements';
update public.app_settings set input = 'select', choices = '[
  {"value": "match", "label": {"ar": "لمباراة واحدة"}},
  {"value": "minutes", "label": {"ar": "لعدد دقائق"}}]'::jsonb
 where key = 'ads.reward_kind';
update public.app_settings set input = 'multi', choices_from = 'tier_features' where key = 'ads.unlocked_features';
update public.app_settings set input = 'select', choices = '[
  {"value": "Asia/Riyadh", "label": {"ar": "الرياض"}},
  {"value": "Asia/Dubai", "label": {"ar": "دبي"}},
  {"value": "Asia/Kuwait", "label": {"ar": "الكويت"}},
  {"value": "Asia/Qatar", "label": {"ar": "الدوحة"}},
  {"value": "Asia/Bahrain", "label": {"ar": "المنامة"}},
  {"value": "Asia/Muscat", "label": {"ar": "مسقط"}},
  {"value": "UTC", "label": {"ar": "التوقيت العالمي"}}]'::jsonb
 where key = 'ads.day_timezone';
update public.app_settings set input = 'multi', choices = '[
  {"value": "fastest", "label": {"ar": "الأسرع"}},
  {"value": "accurate", "label": {"ar": "الأدق"}},
  {"value": "climber", "label": {"ar": "أكبر قفزة"}}]'::jsonb
 where key = 'awards.enabled';
update public.app_settings set input = 'select', choices = '[
  {"value": "after", "label": {"ar": "يبدأ المؤقت بعد انتهاء الفيديو"}},
  {"value": "during", "label": {"ar": "يبدأ المؤقت مع الفيديو"}}]'::jsonb
 where key = 'media.video_timer_mode';

-- ---------------------------------------------------------------------------
-- Colour palettes
-- ---------------------------------------------------------------------------
create table public.theme_palettes (
  key        text primary key check (key ~ '^[a-z0-9_]+$'),
  name       jsonb not null check (name ? 'ar'),
  -- {ink, bg1, bg2, title, sub, bar, bar_icon, accent, on_accent,
  --  modes: {quick: [main, light], top_ten: [...], board: [...]}, tiles: [...]}
  colors     jsonb not null,
  enabled    boolean not null default true,
  sort       int not null default 0,
  updated_at timestamptz not null default now()
);
alter table public.theme_palettes enable row level security;
create policy theme_palettes_select on public.theme_palettes for select to anon, authenticated
  using (enabled or public.has_permission('settings.manage'));
create policy theme_palettes_write on public.theme_palettes for all to authenticated
  using (public.has_permission('settings.manage')) with check (public.has_permission('settings.manage'));
create trigger theme_palettes_updated_at before update on public.theme_palettes
  for each row execute function public.set_updated_at();
create trigger bump_config after insert or update or delete on public.theme_palettes
  for each statement execute function public.bump_config_version();
create trigger audit after insert or update or delete on public.theme_palettes
  for each row execute function public.audit_row('key');

insert into public.theme_palettes (key, name, colors, sort) values
  ('violet', '{"ar": "بنفسجي مرح"}', '{"ink": "#1b0936", "bg1": "#3d1b75", "bg2": "#150727", "title": "#ffd23f",
     "sub": "#d9ccf2", "bar": "#ffffff", "bar_icon": "#3a2470", "accent": "#e0287f", "on_accent": "#ffffff",
     "modes": {"quick": ["#d3237a", "#ff70b1"], "top_ten": ["#6b3ef0", "#a68aff"], "board": ["#12a6c8", "#62d9f1"]},
     "tiles": ["#d3237a", "#6b3ef0", "#12a6c8", "#4b2a8a", "#ffd23f", "#12a6c8"]}', 10),
  ('gold_night', '{"ar": "ليل ذهبي"}', '{"ink": "#0b1030", "bg1": "#26336f", "bg2": "#0d1330", "title": "#ffc83d",
     "sub": "#c9d3f5", "bar": "#ffffff", "bar_icon": "#1c2560", "accent": "#f5a400", "on_accent": "#1a1300",
     "modes": {"quick": ["#11a597", "#53e2cb"], "top_ten": ["#e44c47", "#ff8b74"], "board": ["#e8890a", "#ffc052"]},
     "tiles": ["#11a597", "#e44c47", "#e8890a", "#3a4aa0", "#ffc83d", "#11a597"]}', 20),
  ('gulf_sunset', '{"ar": "غروب الخليج"}', '{"ink": "#2a0f0a", "bg1": "#7b2e3b", "bg2": "#260d15", "title": "#ffe08a",
     "sub": "#f3d6c8", "bar": "#fff6ec", "bar_icon": "#4a1d14", "accent": "#e8562e", "on_accent": "#ffffff",
     "modes": {"quick": ["#df522b", "#ff9c5e"], "top_ten": ["#b03a6c", "#e57aa8"], "board": ["#cf9a36", "#f3cf7a"]},
     "tiles": ["#df522b", "#b03a6c", "#cf9a36", "#8a3a3a", "#ffe08a", "#df522b"]}', 30)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Look settings
-- ---------------------------------------------------------------------------
insert into public.app_settings (key, value, value_type, section, description, is_public, input, choices, choices_from) values
  ('theme.palette', '"violet"', 'text', 'theme', '{"ar": "لوحة الألوان المستعملة في التطبيق"}', true, 'select', null, 'palettes'),
  ('theme.bg_opacity', '0.1', 'number', 'theme', '{"ar": "شفافية خلفية مربعات الفئات (0 إلى 0.4)"}', true, null, null, null),
  ('theme.podium_first', '"#ffc83d"', 'text', 'theme', '{"ar": "لون المركز الأول"}', true, 'color', null, null),
  ('theme.podium_others', '"#cfd6ee"', 'text', 'theme', '{"ar": "لون المركزين الثاني والثالث"}', true, 'color', null, null),
  ('brand.gold_word', '"ذهبي"', 'text', 'brand', '{"ar": "اسم المستوى المدفوع كما يظهر للاعبين"}', true, null, null, null),
  ('brand.gold_icon', '"crown"', 'text', 'brand', '{"ar": "شعار المستوى المدفوع"}', true, 'select', '[
     {"value": "crown", "label": {"ar": "تاج"}}, {"value": "star", "label": {"ar": "نجمة"}},
     {"value": "gem", "label": {"ar": "جوهرة"}}, {"value": "bolt", "label": {"ar": "برق"}},
     {"value": "trophy", "label": {"ar": "كأس"}}]', null),
  ('brand.gold_color', '"#ffc83d"', 'text', 'brand', '{"ar": "لون المستوى المدفوع"}', true, 'color', null, null),
  ('teams.t1_name', '"الفريق الوردي"', 'text', 'teams', '{"ar": "اسم الفريق 1"}', true, null, null, null),
  ('teams.t1_color', '"#e0287f"', 'text', 'teams', '{"ar": "لون الفريق 1"}', true, 'color', null, null),
  ('teams.t2_name', '"الفريق السماوي"', 'text', 'teams', '{"ar": "اسم الفريق 2"}', true, null, null, null),
  ('teams.t2_color', '"#19b6d9"', 'text', 'teams', '{"ar": "لون الفريق 2"}', true, 'color', null, null),
  ('teams.t3_name', '"الفريق الأصفر"', 'text', 'teams', '{"ar": "اسم الفريق 3"}', true, null, null, null),
  ('teams.t3_color', '"#ffc21a"', 'text', 'teams', '{"ar": "لون الفريق 3"}', true, 'color', null, null),
  ('teams.t4_name', '"الفريق الأخضر"', 'text', 'teams', '{"ar": "اسم الفريق 4"}', true, null, null, null),
  ('teams.t4_color', '"#34c46e"', 'text', 'teams', '{"ar": "لون الفريق 4"}', true, 'color', null, null),
  ('teams.t5_name', '"الفريق البنفسجي"', 'text', 'teams', '{"ar": "اسم الفريق 5"}', true, null, null, null),
  ('teams.t5_color', '"#7c4dff"', 'text', 'teams', '{"ar": "لون الفريق 5"}', true, 'color', null, null),
  ('teams.t6_name', '"الفريق البرتقالي"', 'text', 'teams', '{"ar": "اسم الفريق 6"}', true, null, null, null),
  ('teams.t6_color', '"#ff7a1a"', 'text', 'teams', '{"ar": "لون الفريق 6"}', true, 'color', null, null),
  ('character.tabs', '["color", "face", "extra"]', 'json', 'character', '{"ar": "تبويبات صفحة الشخصية وترتيبها"}', true, 'multi', '[
     {"value": "color", "label": {"ar": "اللون"}}, {"value": "face", "label": {"ar": "الوجه"}},
     {"value": "extra", "label": {"ar": "الإضافات"}}]', null),
  ('character.dice', 'true', 'bool', 'character', '{"ar": "زر النرد (شخصية عشوائية)"}', true, null, null, null),
  ('character.hero_image', '""', 'text', 'character', '{"ar": "صورة كبيرة أعلى صفحة الشخصية (فارغ = الشخصية نفسها)"}', true, null, null, null),
  ('character.default_color', '"violet"', 'text', 'character', '{"ar": "لون الشخصية للاعب الجديد"}', true, 'select', null, 'part_color'),
  ('character.default_face', '"confident"', 'text', 'character', '{"ar": "وجه الشخصية للاعب الجديد"}', true, 'select', null, 'part_face'),
  ('character.default_extra', '"none"', 'text', 'character', '{"ar": "إضافة الشخصية للاعب الجديد"}', true, 'select', null, 'part_extra')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Texts: colour and hide; game modes: icon and colour
-- ---------------------------------------------------------------------------
alter table public.ui_texts
  add column color text check (color is null or color ~ '^#[0-9a-fA-F]{6}$'),
  add column hidden boolean not null default false;
alter table public.game_modes
  add column icon text not null default 'bolt',
  add column color text check (color is null or color ~ '^#[0-9a-fA-F]{6}$');
update public.game_modes set icon = case key when 'top_ten' then 'cup' when 'board' then 'grid' else 'bolt' end;

-- ---------------------------------------------------------------------------
-- The quiz-bot character
-- ---------------------------------------------------------------------------
insert into public.tier_features (key, name, value_type, default_value, sort) values
  ('gold_characters', '{"ar": "ألوان ووجوه وإضافات ذهبية للشخصية"}', 'bool', 'false', 90)
on conflict (key) do nothing;
insert into public.tier_feature_values (tier_id, feature_key, value)
select t.id, 'gold_characters', 'true'::jsonb from public.tiers t where t.key = 'gold'
on conflict do nothing;

create table public.avatar_parts (
  id         uuid primary key default gen_random_uuid(),
  kind       text not null check (kind in ('color', 'face', 'extra')),
  key        text not null check (key ~ '^[a-z0-9_]+$'),
  name       jsonb not null check (name ? 'ar'),
  -- color: {main, light, dark}; face / extra: {svg, back?, no_antenna?}
  data       jsonb not null,
  gold       boolean not null default false,
  enabled    boolean not null default true,
  sort       int not null default 0,
  updated_at timestamptz not null default now(),
  unique (kind, key)
);
alter table public.avatar_parts enable row level security;
create policy avatar_parts_select on public.avatar_parts for select to anon, authenticated
  using (enabled or public.has_permission('settings.manage'));
create policy avatar_parts_write on public.avatar_parts for all to authenticated
  using (public.has_permission('settings.manage')) with check (public.has_permission('settings.manage'));
create trigger avatar_parts_updated_at before update on public.avatar_parts
  for each row execute function public.set_updated_at();
create trigger bump_config after insert or update or delete on public.avatar_parts
  for each statement execute function public.bump_config_version();
create trigger audit after insert or update or delete on public.avatar_parts
  for each row execute function public.audit_row();

insert into public.avatar_parts (kind, key, name, data, gold, sort) values
  ('color', 'violet', '{"ar":"بنفسجي"}', '{"main":"#7c4dff","light":"#b39dff","dark":"#4a24b8"}', false, 10),
  ('color', 'pink', '{"ar":"وردي"}', '{"main":"#e0287f","light":"#ff79b4","dark":"#9a1253"}', false, 20),
  ('color', 'cyan', '{"ar":"سماوي"}', '{"main":"#19b6d9","light":"#7fe3f5","dark":"#0b7590"}', false, 30),
  ('color', 'yellow', '{"ar":"أصفر"}', '{"main":"#ffc21a","light":"#ffe27a","dark":"#b07d00"}', false, 40),
  ('color', 'green', '{"ar":"أخضر"}', '{"main":"#34c46e","light":"#8ff0b0","dark":"#1a7a40"}', false, 50),
  ('color', 'orange', '{"ar":"برتقالي"}', '{"main":"#ff7a1a","light":"#ffb27a","dark":"#b04a00"}', false, 60),
  ('color', 'red', '{"ar":"أحمر"}', '{"main":"#ef3b4f","light":"#ff8c99","dark":"#a3172a"}', false, 70),
  ('color', 'blue', '{"ar":"أزرق"}', '{"main":"#4361ee","light":"#9fb0ff","dark":"#22339e"}', false, 80),
  ('color', 'gold', '{"ar":"ذهبي"}', '{"main":"#f2b705","light":"#fff0a0","dark":"#9a6b00"}', true, 90),
  ('color', 'night', '{"ar":"ليلي"}', '{"main":"#3a3150","light":"#7a6f96","dark":"#16111f"}', true, 100),
  ('face', 'confident', '{"ar":"واثق"}', '{"svg":"<path d=\"M38 54 L52 58 M82 54 L68 58\" stroke=\"#1f1640\" stroke-width=\"3.2\" stroke-linecap=\"round\"/><ellipse cx=\"46\" cy=\"65\" rx=\"5.5\" ry=\"7\" fill=\"#1f1640\"/><circle cx=\"48\" cy=\"62\" r=\"2\" fill=\"#fff\"/><ellipse cx=\"74\" cy=\"65\" rx=\"5.5\" ry=\"7\" fill=\"#1f1640\"/><circle cx=\"76\" cy=\"62\" r=\"2\" fill=\"#fff\"/><path d=\"M49 77 Q60 94 71 77 Z\" fill=\"#3a1430\"/><ellipse cx=\"60\" cy=\"85.5\" rx=\"5.5\" ry=\"3.2\" fill=\"#ff6f8e\"/>"}', false, 10),
  ('face', 'wink', '{"ar":"غمزة"}', '{"svg":"<ellipse cx=\"46\" cy=\"65\" rx=\"5.5\" ry=\"7\" fill=\"#1f1640\"/><circle cx=\"48\" cy=\"62\" r=\"2\" fill=\"#fff\"/><path d=\"M68 67 Q74 58 80 67\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3.6\" stroke-linecap=\"round\"/><path d=\"M49 77 Q60 94 71 77 Z\" fill=\"#3a1430\"/><ellipse cx=\"60\" cy=\"85.5\" rx=\"5.5\" ry=\"3.2\" fill=\"#ff6f8e\"/><ellipse cx=\"36\" cy=\"78\" rx=\"5\" ry=\"3\" fill=\"#ff8fa3\" opacity=\".55\"/><ellipse cx=\"84\" cy=\"78\" rx=\"5\" ry=\"3\" fill=\"#ff8fa3\" opacity=\".55\"/>"}', false, 20),
  ('face', 'happy', '{"ar":"سعيد"}', '{"svg":"<path d=\"M40 67 Q46 58 52 67\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3.6\" stroke-linecap=\"round\"/><path d=\"M68 67 Q74 58 80 67\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3.6\" stroke-linecap=\"round\"/><path d=\"M49 77 Q60 94 71 77 Z\" fill=\"#3a1430\"/><ellipse cx=\"60\" cy=\"85.5\" rx=\"5.5\" ry=\"3.2\" fill=\"#ff6f8e\"/>"}', false, 30),
  ('face', 'calm', '{"ar":"هادئ"}', '{"svg":"<path d=\"M40 63 Q46 70 52 63\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3.4\" stroke-linecap=\"round\"/><path d=\"M68 63 Q74 70 80 63\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3.4\" stroke-linecap=\"round\"/><path d=\"M53 80 Q60 86 67 80\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3\" stroke-linecap=\"round\"/><ellipse cx=\"36\" cy=\"78\" rx=\"5\" ry=\"3\" fill=\"#ff8fa3\" opacity=\".55\"/><ellipse cx=\"84\" cy=\"78\" rx=\"5\" ry=\"3\" fill=\"#ff8fa3\" opacity=\".55\"/>"}', false, 40),
  ('face', 'surprised', '{"ar":"متفاجئ"}', '{"svg":"<path d=\"M39 53 Q46 48 52 53 M68 53 Q74 48 81 53\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3\" stroke-linecap=\"round\"/><circle cx=\"46\" cy=\"66\" r=\"6.5\" fill=\"#1f1640\"/><circle cx=\"48.2\" cy=\"63.5\" r=\"2.2\" fill=\"#fff\"/><circle cx=\"74\" cy=\"66\" r=\"6.5\" fill=\"#1f1640\"/><circle cx=\"76.2\" cy=\"63.5\" r=\"2.2\" fill=\"#fff\"/><ellipse cx=\"60\" cy=\"83\" rx=\"5\" ry=\"6\" fill=\"#3a1430\"/>"}', false, 50),
  ('face', 'squint', '{"ar":"مستمتع"}', '{"svg":"<path d=\"M41 59 L50 64 L41 69 M79 59 L70 64 L79 69\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3.4\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/><path d=\"M52 80 q4 5 8 0 q4 5 8 0\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3\" stroke-linecap=\"round\"/><ellipse cx=\"36\" cy=\"78\" rx=\"5\" ry=\"3\" fill=\"#ff8fa3\" opacity=\".55\"/><ellipse cx=\"84\" cy=\"78\" rx=\"5\" ry=\"3\" fill=\"#ff8fa3\" opacity=\".55\"/>"}', false, 60),
  ('face', 'stars', '{"ar":"نجوم"}', '{"svg":"<circle cx=\"46\" cy=\"65\" r=\"8\" fill=\"#1f1640\"/><path d=\"M46 59 L47.6 63.4 L52 65 L47.6 66.6 L46 71 L44.4 66.6 L40 65 L44.4 63.4 Z\" fill=\"#ffd23f\"/><circle cx=\"74\" cy=\"65\" r=\"8\" fill=\"#1f1640\"/><path d=\"M74 59 L75.6 63.4 L80 65 L75.6 66.6 L74 71 L72.4 66.6 L68 65 L72.4 63.4 Z\" fill=\"#ffd23f\"/><path d=\"M49 77 Q60 94 71 77 Z\" fill=\"#3a1430\"/><ellipse cx=\"60\" cy=\"85.5\" rx=\"5.5\" ry=\"3.2\" fill=\"#ff6f8e\"/>"}', true, 70),
  ('face', 'smug', '{"ar":"واثق جداً"}', '{"svg":"<path d=\"M40 64 h12\" stroke=\"#1f1640\" stroke-width=\"3.2\" stroke-linecap=\"round\"/><path d=\"M41 64 a5 5 0 0 0 10 0 z\" fill=\"#1f1640\"/><path d=\"M68 64 h12\" stroke=\"#1f1640\" stroke-width=\"3.2\" stroke-linecap=\"round\"/><path d=\"M69 64 a5 5 0 0 0 10 0 z\" fill=\"#1f1640\"/><path d=\"M53 82 Q63 87 69 78\" fill=\"none\" stroke=\"#1f1640\" stroke-width=\"3\" stroke-linecap=\"round\"/>"}', true, 80),
  ('extra', 'none', '{"ar":"بدون"}', '{"svg":""}', false, 10),
  ('extra', 'glasses', '{"ar":"نظارة"}', '{"svg":"<rect x=\"30\" y=\"56\" width=\"26\" height=\"17\" rx=\"7\" fill=\"#1f1640\"/><rect x=\"64\" y=\"56\" width=\"26\" height=\"17\" rx=\"7\" fill=\"#1f1640\"/><path d=\"M56 61 h8\" stroke=\"#1f1640\" stroke-width=\"3\"/><path d=\"M35 60 l6 0 M69 60 l6 0\" stroke=\"#fff\" stroke-width=\"2.4\" stroke-linecap=\"round\" opacity=\".45\"/>"}', false, 20),
  ('extra', 'headphones', '{"ar":"سماعات"}', '{"svg":"<path d=\"M16 56 Q16 18 60 18 Q104 18 104 56\" fill=\"none\" stroke=\"#2a2340\" stroke-width=\"6\" stroke-linecap=\"round\"/><rect x=\"6\" y=\"50\" width=\"15\" height=\"28\" rx=\"7\" fill=\"#2a2340\"/><rect x=\"99\" y=\"50\" width=\"15\" height=\"28\" rx=\"7\" fill=\"#2a2340\"/><rect x=\"9\" y=\"56\" width=\"5\" height=\"16\" rx=\"2.5\" fill=\"#ff5fa2\"/><rect x=\"106\" y=\"56\" width=\"5\" height=\"16\" rx=\"2.5\" fill=\"#ff5fa2\"/>"}', false, 30),
  ('extra', 'grad_cap', '{"ar":"قبعة تخرج"}', '{"svg":"<path d=\"M34 30 h52 v-8 Q60 14 34 22 z\" fill=\"#1f1640\"/><path d=\"M60 4 L106 18 L60 32 L14 18 Z\" fill=\"#2a2340\"/><path d=\"M60 18 L96 22 L96 38\" fill=\"none\" stroke=\"#ffd23f\" stroke-width=\"2.6\" stroke-linecap=\"round\"/><circle cx=\"96\" cy=\"40\" r=\"3.5\" fill=\"#ffd23f\"/>","no_antenna":true}', false, 40),
  ('extra', 'shemagh', '{"ar":"شماغ"}', '{"svg":"<path d=\"M12 54 C12 30 30 24 60 24 C90 24 108 30 108 54 C88 44 32 44 12 54 Z\" fill=\"url(#shm)\" stroke=\"#d8cfe4\" stroke-width=\"2\"/><path d=\"M15 47 C34 37 86 37 105 47\" fill=\"none\" stroke=\"#151018\" stroke-width=\"5\" stroke-linecap=\"round\"/><path d=\"M16 41 C35 31 85 31 104 41\" fill=\"none\" stroke=\"#151018\" stroke-width=\"4\" stroke-linecap=\"round\"/>","back":"<path d=\"M8 44 Q60 4 112 44 L116 108 Q108 100 102 110 L100 52 L20 52 L18 110 Q12 100 4 108 Z\" fill=\"url(#shm)\" stroke=\"#d8cfe4\" stroke-width=\"2\"/>","no_antenna":true}', true, 50),
  ('extra', 'crown', '{"ar":"تاج"}', '{"svg":"<path d=\"M42 30 L44 10 L52 19 L60 5 L68 19 L76 10 L78 30 Z\" fill=\"#ffcf33\" stroke=\"#b8860b\" stroke-width=\"2\" stroke-linejoin=\"round\"/><circle cx=\"60\" cy=\"22\" r=\"3\" fill=\"#e0287f\"/>"}', true, 60)
on conflict (kind, key) do nothing;

-- A player's character: {color, face, extra} part keys.
alter table public.profiles add column bot jsonb;

create or replace function public.set_my_bot(color text, face text, extra text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  gold_ok boolean := public.user_flag(uid, 'gold_characters') or public.has_permission('game.test_mode');
begin
  if exists (
    select 1 from (values ('color', color), ('face', face), ('extra', extra)) v(kind, k)
     where not exists (select 1 from public.avatar_parts p
                        where p.kind = v.kind and p.key = v.k and p.enabled and (gold_ok or not p.gold))) then
    perform public.room_error('bad_character');
  end if;
  update public.profiles set bot = jsonb_build_object('color', color, 'face', face, 'extra', extra) where id = uid;
end;
$$;
revoke execute on function public.set_my_bot(text, text, text) from public, anon;

insert into public.ui_texts (key, locale, value) values
  ('room.error.bad_character', 'ar', 'هذا الجزء من الشخصية غير متاح لك')
on conflict (key, locale) do nothing;

-- Room state: + each player's character.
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
        'last_seen_at', p.last_seen_at, 'wants_again', p.wants_again,
        'bot', (select pr.bot from public.profiles pr where pr.id = p.user_id)) order by p.joined_at)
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
