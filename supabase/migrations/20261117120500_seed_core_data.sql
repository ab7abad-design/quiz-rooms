-- Starting data. Every value here can be changed later from the dashboard;
-- it lives in the database so the app has no hard-coded numbers.

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------
insert into public.permissions (key, description, owner_default, sort) values
  ('questions.review', '{"ar": "مراجعة الأسئلة: اعتماد وتعديل ورفض"}', false, 10),
  ('questions.write',  '{"ar": "إضافة الأسئلة"}', false, 20),
  ('media.upload',     '{"ar": "رفع الصور والفيديو"}', false, 30),
  ('chat.moderate',    '{"ar": "البلاغات والدردشة: حذف رسائل، كتم، حظر"}', false, 40),
  ('rooms.moderate',   '{"ar": "الغرف: إغلاق غرفة، طرد لاعب"}', false, 50),
  ('chat.config',      '{"ar": "الكلمات الممنوعة والنصوص الجاهزة"}', false, 60),
  ('stats.view',       '{"ar": "عرض الإحصائيات"}', false, 70),
  ('bank.manage',      '{"ar": "التصنيفات والفئات: إضافة ونقل ونسخ وإيقاف وحذف"}', true, 100),
  ('pricing.manage',   '{"ar": "الأسعار والاشتراكات"}', true, 110),
  ('tiers.manage',     '{"ar": "مستويات الحسابات وحدودها"}', true, 120),
  ('tiers.grant',      '{"ar": "منح المستويات يدوياً"}', true, 130),
  ('game.config',      '{"ar": "الأنماط والنقاط والمؤقتات والوسائل والشاشات الانتقالية"}', true, 140),
  ('ads.config',       '{"ar": "الإعلانات المكافئة"}', true, 150),
  ('settings.manage',  '{"ar": "الإعدادات العامة والأفاتارات والأصوات وإجبار التحديث"}', true, 160),
  ('texts.manage',     '{"ar": "نصوص التطبيق"}', true, 170),
  ('staff.manage',     '{"ar": "تعيين المشرفين وأدوارهم"}', true, 180),
  ('audit.view',       '{"ar": "سجل أعمال المشرفين"}', true, 190);

-- ---------------------------------------------------------------------------
-- Tiers and their features
-- ---------------------------------------------------------------------------
insert into public.tiers (key, name, badge, rank, default_for) values
  ('guest',  '{"ar": "زائر"}', '{}', 0, 'guest'),
  ('normal', '{"ar": "عادي"}', '{}', 10, 'registered'),
  ('gold',   '{"ar": "ذهبي"}', '{"ar": "ذهبي", "color": "gold"}', 20, null);

insert into public.tier_features (key, name, value_type, default_value, sort) values
  ('max_teams',           '{"ar": "أقصى عدد فرق"}', 'int', '2', 10),
  ('max_rounds',          '{"ar": "أقصى عدد جولات"}', 'int', '10', 20),
  ('max_players',         '{"ar": "أقصى عدد مشاركين"}', 'int', '8', 30),
  ('board_levels',        '{"ar": "مستويات لوحة الفئات"}', 'int', '3', 40),
  ('board_categories',    '{"ar": "فئات لوحة الفئات"}', 'int', '6', 50),
  ('exclusive_chat',      '{"ar": "نصوص دردشة حصرية"}', 'bool', 'false', 60),
  ('kick_immune_creator', '{"ar": "لا يمكن طرده وهو منشئ الغرفة"}', 'bool', 'false', 70),
  ('public_chat_write',   '{"ar": "الكتابة في الدردشة العامة"}', 'bool', 'true', 80);

insert into public.tier_feature_values (tier_id, feature_key, value)
select t.id, v.feature_key, v.value::jsonb
from public.tiers t
join (values
  ('guest',  'public_chat_write',   'false'),
  ('gold',   'max_teams',           '6'),
  ('gold',   'max_rounds',          '30'),
  ('gold',   'max_players',         '16'),
  ('gold',   'board_levels',        '5'),
  ('gold',   'board_categories',    '10'),
  ('gold',   'exclusive_chat',      'true'),
  ('gold',   'kick_immune_creator', 'true')
) as v(tier_key, feature_key, value) on v.tier_key = t.key;

-- ---------------------------------------------------------------------------
-- Formats, scoring types, add-ons, compatibility
-- ---------------------------------------------------------------------------
insert into public.question_formats (key, name, params, sort) values
  ('top_ten', '{"ar": "توب تن"}',
     '{"answers": 10, "attempts": 3, "rank_points": [1,2,3,4,5,6,7,8,9,10], "max_points": 27}', 10),
  ('order',   '{"ar": "رتّب العناصر"}',
     '{"min_items": 4, "max_items": 6, "points_per_item": 2, "full_order_bonus": 5}', 20),
  ('mcq',     '{"ar": "خيارات متعددة"}',
     '{"options": 4, "points": 10}', 30),
  ('typed',   '{"ar": "الكتابة العادية"}',
     '{"points": 10}', 40),
  ('bluff',   '{"ar": "الخداع"}',
     '{"pick_correct_points": 10, "fooled_points_each": 3, "wrote_correct_points": 5}', 50);

insert into public.scoring_types (key, name, params, sort) values
  ('correct', '{"ar": "الإجابة الصحيحة"}', '{}', 10),
  ('speed',   '{"ar": "السرعة"}',
     '{"points": [10, 8, 6, 5, 4, 3], "multipliers": [1.5, 1.3, 1.2, 1], "multiplier_formats": ["top_ten", "order"]}', 20);

insert into public.rule_addons (key, name, params, draw_chance, sort) values
  ('first_correct', '{"ar": "أول إجابة صحيحة"}', '{"bonus": 5}', 0.25, 10),
  ('memory',        '{"ar": "الذاكرة"}', '{"bonus_per_correct": 2, "show_ms": 5000, "requires_media": true}', 0.25, 20);

insert into public.rule_compatibility (format_key, component_kind, component_key, allowed, note)
select f.key, c.kind, c.key,
       not (f.key = 'bluff' and c.key = 'first_correct'),
       case
         when f.key = 'top_ten' and c.key = 'first_correct' then '{"ar": "قفل الإجابات"}'::jsonb
         when f.key = 'bluff' and c.key = 'speed' then '{"ar": "في مرحلة الاختيار"}'::jsonb
         else '{}'::jsonb
       end
from public.question_formats f
cross join (values ('scoring', 'correct'), ('scoring', 'speed'), ('addon', 'first_correct'), ('addon', 'memory')) as c(kind, key);

-- ---------------------------------------------------------------------------
-- Lifelines
-- ---------------------------------------------------------------------------
insert into public.lifelines (key, name, description, params, affects_others, sort) values
  ('remove_two',    '{"ar": "حذف إجابتين"}',   '{"ar": "تحذف خيارين خاطئين"}', '{"remove": 2}', false, 10),
  ('double',        '{"ar": "مضاعفة النقاط"}', '{"ar": "نقاط السؤال × 2"}', '{"multiplier": 2}', false, 20),
  ('extra_time',    '{"ar": "وقت إضافي"}',     '{"ar": "ثوانٍ إضافية لك وحدك"}', '{"seconds": 10}', false, 30),
  ('hint',          '{"ar": "تلميح"}',         '{"ar": "أول حرف، أو عنصر في مكانه، أو إجابة من القائمة"}', '{}', false, 40),
  ('second_chance', '{"ar": "محاولة ثانية"}',  '{"ar": "فرصة أخرى بعد الخطأ"}', '{}', false, 50),
  ('swap_question', '{"ar": "تغيير السؤال"}',  '{"ar": "سؤال آخر بنفس القانون لك وحدك"}', '{}', false, 60),
  ('freeze',        '{"ar": "تجميد منافس"}',   '{"ar": "لاعب تختاره لا يجيب أول ثوانٍ"}',
     '{"seconds": 5, "requires_any": ["speed", "first_correct"]}', true, 70);

insert into public.lifeline_formats (lifeline_key, format_key)
select l, f from (values
  ('remove_two', 'mcq'), ('remove_two', 'bluff'),
  ('hint', 'typed'), ('hint', 'order'), ('hint', 'top_ten'),
  ('second_chance', 'mcq'), ('second_chance', 'typed')
) as v(l, f)
union all
select l.key, f.key
from public.lifelines l cross join public.question_formats f
where l.key in ('double', 'extra_time', 'swap_question', 'freeze');

-- ---------------------------------------------------------------------------
-- Game modes
-- ---------------------------------------------------------------------------
insert into public.game_modes (key, name, description, delivery, team_delivery, rule_mode, creator_options, params, sort) values
  ('quick', '{"ar": "سؤال سريع"}', '{"ar": "كل سؤال بقانون عشوائي"}',
     'all', 'all', 'random_draw',
     '["categories", "question_time", "rounds", "max_players", "lifelines", "private", "teams"]',
     '{"lifelines_per_player": "all", "double_mode": "no_risk"}', 10),
  ('top_ten', '{"ar": "توب تن"}', '{"ar": "كل الأسئلة توب تن"}',
     'all', 'team_rotation', 'fixed',
     '["categories", "question_time", "rounds", "max_players", "private", "teams"]',
     '{"team_duplicate_costs_attempt": false}', 20),
  ('board', '{"ar": "لوحة الفئات"}', '{"ar": "اختر خانة من اللوحة"}',
     'board_turns', 'board_turns', 'random_draw',
     '["categories", "question_time", "category_count", "max_players", "lifelines", "private", "teams"]',
     '{"lifelines_per_player": "all", "double_mode": "no_risk"}', 30);

insert into public.mode_components (mode_id, component_kind, component_key)
select m.id, c.kind, c.key
from public.game_modes m
join (values
  ('quick', 'format', 'top_ten'), ('quick', 'format', 'order'), ('quick', 'format', 'mcq'),
  ('quick', 'format', 'typed'), ('quick', 'format', 'bluff'),
  ('quick', 'scoring', 'correct'), ('quick', 'scoring', 'speed'),
  ('quick', 'addon', 'first_correct'), ('quick', 'addon', 'memory'),
  ('top_ten', 'format', 'top_ten'), ('top_ten', 'scoring', 'correct'),
  ('board', 'format', 'top_ten'), ('board', 'format', 'order'), ('board', 'format', 'mcq'),
  ('board', 'format', 'typed'), ('board', 'scoring', 'correct'), ('board', 'addon', 'memory')
) as c(mode_key, kind, key) on c.mode_key = m.key;

insert into public.mode_components (mode_id, component_kind, component_key)
select m.id, 'lifeline', l.key
from public.game_modes m cross join public.lifelines l
where m.key in ('quick', 'board');

insert into public.board_levels (mode_id, level, points)
select m.id, v.level, v.points
from public.game_modes m
cross join (values (1, 300), (2, 600), (3, 900), (4, 1200), (5, 1500)) as v(level, points)
where m.key = 'board';

-- ---------------------------------------------------------------------------
-- Question groups and categories (46 categories)
-- ---------------------------------------------------------------------------
with g(sort, name, cats) as (values
  (10, 'منوعات',     array['شعارات', 'مطاعم', 'أسئلة غريبة', 'هواتف', 'معلومات عامة', 'سيارات', 'غينيس', 'بورصة', 'تطبيقات', 'أمثال', 'شخصيات']),
  (20, 'علوم',       array['رياضيات', 'الفلك', 'الأحياء', 'هندسة', 'طب', 'علم النفس', 'الحيوانات', 'الاختراعات']),
  (30, 'مشاهير',     array['من هو؟', 'أعمال']),
  (40, 'جغرافيا',    array['معالم', 'خمّن الجواز', 'عواصم', 'خرائط', 'أعلام', 'الوطن العربي']),
  (50, 'تاريخ وأدب', array['حضارات', 'إسلاميات', 'قرآن', 'الأوائل', 'السيرة النبوية', 'الصحابة', 'تاريخ الجزيرة العربية']),
  (60, 'رياضة',      array['الدوري السعودي', 'الدوري الإنجليزي', 'الدوري الإسباني', 'دوري الأبطال', 'كأس العالم', 'رياضات أخرى']),
  (70, 'ترفيه',      array['أفلام', 'مسلسلات خليجية', 'أنمي', 'ألعاب فيديو']),
  (80, 'طعام',       array['أكلات شعبية', 'مطابخ العالم'])
),
ins as (
  insert into public.question_groups (name, sort)
  select jsonb_build_object('ar', name), sort from g
  returning id, name ->> 'ar' as name
)
insert into public.question_categories (group_id, name, sort)
select ins.id, jsonb_build_object('ar', c.cat), c.ord * 10
from ins
join g on g.name = ins.name
cross join lateral unnest(g.cats) with ordinality as c(cat, ord);

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
insert into public.app_settings (key, value, value_type, section, description, is_public) values
  -- timers (milliseconds)
  ('timer.ready_countdown_ms',  '45000', 'int', 'timers', '{"ar": "مؤقت الانطلاق بعد أول «جاهز»"}', true),
  ('timer.ready_countdown_resets', '1', 'int', 'timers', '{"ar": "مرات إعادة مؤقت الانطلاق عند انضمام لاعب"}', true),
  ('timer.rule_card_ms',        '4000', 'int', 'timers', '{"ar": "بطاقة القانون"}', true),
  ('timer.lifeline_window_ms',  '5000', 'int', 'timers', '{"ar": "نافذة اختيار الوسيلة"}', true),
  ('timer.reveal_ms',           '5000', 'int', 'timers', '{"ar": "كشف الإجابة"}', true),
  ('timer.results_ms',          '6000', 'int', 'timers', '{"ar": "عرض النتائج"}', true),
  ('timer.board_pick_ms',      '15000', 'int', 'timers', '{"ar": "وقت اختيار الخانة في لوحة الفئات"}', true),
  ('timer.absence_kick_ms',   '120000', 'int', 'timers', '{"ar": "مدة الغياب قبل الإخراج"}', true),
  ('room.question_time_default_ms', '20000', 'int', 'rooms', '{"ar": "وقت السؤال الافتراضي"}', true),
  ('room.rounds_default',       '10', 'int', 'rooms', '{"ar": "عدد الجولات الافتراضي"}', true),
  ('room.kick_vote_pct',        '75', 'int', 'rooms', '{"ar": "نسبة الموافقة على الطرد"}', true),
  ('room.heartbeat_ms',      '10000', 'int', 'rooms', '{"ar": "تحديث «آخر ظهور» من الجوال"}', true),
  -- answers
  ('answer.typo_similarity',  '0.6', 'number', 'answers', '{"ar": "حد التشابه لقبول الخطأ الإملائي (0 إلى 1)"}', false),
  ('answer.bluff_reject_similarity', '0.7', 'number', 'answers', '{"ar": "حد رفض الجواب المزيف القريب من الصحيح"}', false),
  -- chat
  ('chat.min_interval_ms',    '3000', 'int', 'chat', '{"ar": "أقل فاصل بين رسالتين"}', false),
  ('chat.duplicate_window_ms', '30000', 'int', 'chat', '{"ar": "منع تكرار نفس الرسالة خلال"}', false),
  ('chat.max_length',          '200', 'int', 'chat', '{"ar": "أقصى طول للرسالة"}', true),
  -- retention
  ('retention.match_details_days', '2', 'int', 'retention', '{"ar": "حفظ تفاصيل المباريات"}', false),
  ('retention.public_chat_days',   '7', 'int', 'retention', '{"ar": "حفظ الدردشة العامة"}', false),
  ('retention.inactive_guest_days', '90', 'int', 'retention', '{"ar": "حذف الزوار غير النشطين بعد"}', false),
  -- guests
  ('guest.signup_reminder_after_matches', '3', 'int', 'accounts', '{"ar": "تذكير الزائر بالتسجيل بعد عدد مباريات"}', true),
  ('subscription.trial_enabled', 'false', 'bool', 'subscriptions', '{"ar": "التجربة المجانية"}', true),
  ('subscription.trial_days',    '3', 'int', 'subscriptions', '{"ar": "مدة التجربة المجانية"}', true),
  -- rewarded ads
  ('ads.enabled',          'false', 'bool', 'ads', '{"ar": "تشغيل الإعلانات المكافئة"}', true),
  ('ads.required_views',   '3', 'int', 'ads', '{"ar": "عدد الإعلانات للمكافأة"}', true),
  ('ads.reward_kind',      '"match"', 'text', 'ads', '{"ar": "نوع المكافأة: match أو minutes"}', true),
  ('ads.reward_minutes',   '30', 'int', 'ads', '{"ar": "مدة المكافأة بالدقائق"}', true),
  ('ads.daily_limit',      '3', 'int', 'ads', '{"ar": "الحد اليومي للمكافآت"}', true),
  ('ads.unlocked_features', '["max_teams", "max_rounds", "max_players", "board_levels", "board_categories", "exclusive_chat"]', 'json', 'ads', '{"ar": "المزايا الذهبية التي تُفتح"}', true),
  ('ads.audiences',        '["guest", "normal"]', 'json', 'ads', '{"ar": "من يرى الإعلانات"}', true),
  ('ads.placements',       '["create_room", "upgrade", "account"]', 'json', 'ads', '{"ar": "أماكن زر الإعلان"}', true),
  ('ads.day_timezone',     '"Asia/Riyadh"', 'text', 'ads', '{"ar": "بداية اليوم للحد اليومي"}', true),
  -- media
  ('media.video_max_ms',   '15000', 'int', 'media', '{"ar": "أقصى مدة للفيديو"}', true),
  ('media.video_max_bytes', '10485760', 'int', 'media', '{"ar": "أقصى حجم للفيديو"}', true),
  ('media.image_max_bytes', '2097152', 'int', 'media', '{"ar": "أقصى حجم للصورة"}', true),
  ('media.video_timer_mode', '"after"', 'text', 'media', '{"ar": "المؤقت يبدأ بعد الفيديو (after) أو أثناءه (during)"}', true),
  -- staff
  ('staff.show_badges',    'true', 'bool', 'staff', '{"ar": "شارة المشرف في الدردشة"}', true);

insert into public.sounds (key) values
  ('countdown'), ('correct'), ('wrong'), ('round_start'), ('winner'), ('tick');

insert into public.transition_screens (key, text_key, duration_ms, animation, sound_key, sort) values
  ('countdown',     'transition.countdown',     3000, 'countdown', 'countdown', 10),
  ('round_x_of_y',  'transition.round_x_of_y',  1500, 'slide', 'round_start', 20),
  ('rule_draw',     'transition.rule_draw',     2500, 'spin', null, 30),
  ('last_round',    'transition.last_round',    1500, 'pulse', null, 40),
  ('leader_change', 'transition.leader_change', 1500, 'slide', null, 50),
  ('winner',        'transition.winner',        4000, 'confetti', 'winner', 60);

insert into public.ui_texts (key, locale, value) values
  ('transition.countdown',     'ar', 'استعد!'),
  ('transition.round_x_of_y',  'ar', 'الجولة {current} من {total}'),
  ('transition.rule_draw',     'ar', 'قانون السؤال'),
  ('transition.last_round',    'ar', 'الجولة الأخيرة'),
  ('transition.leader_change', 'ar', '{name} في الصدارة'),
  ('transition.winner',        'ar', 'الفائز: {name}'),
  ('home.tab.games',           'ar', 'أنواع الألعاب'),
  ('home.tab.public_chat',     'ar', 'الدردشة العامة'),
  ('home.tab.account',         'ar', 'حسابي'),
  ('app.force_update.title',   'ar', 'تحديث مطلوب'),
  ('app.force_update.body',    'ar', 'يوجد إصدار جديد من التطبيق. حدّثه لتكمل اللعب.'),
  ('guest.signup_reminder',    'ar', 'سجّل دخولك حتى لا تضيع إحصائياتك إذا حذفت التطبيق.');

insert into public.app_versions (platform, min_version, latest_version) values
  ('android', '1.0.0', '1.0.0'),
  ('ios',     '1.0.0', '1.0.0'),
  ('web',     '1.0.0', '1.0.0');
