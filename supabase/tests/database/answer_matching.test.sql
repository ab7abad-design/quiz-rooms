-- Typed answers: normalisation + small spelling mistakes.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(14);

-- A typed question with aliases and a top-ten question, saved as the server.
create or replace function pg_temp.save(fmt text, prompt text, answers jsonb) returns uuid language sql as $$
  select public.admin_save_question(jsonb_build_object(
    'category_id', (select id from public.question_categories where name ->> 'ar' = 'عواصم'),
    'format_key', fmt, 'level', 1, 'prompt', prompt,
    'mode_ids', (select jsonb_agg(id) from public.game_modes where key = 'quick'),
    'answers', answers))
$$;
create temp table t (name text primary key, id uuid);
insert into t values
  ('muscat', pg_temp.save('typed', 'اختبار مسقط', '[{"text": "مسقط"}]')),
  ('riyadh', pg_temp.save('typed', 'اختبار الرياض', '[{"text": "الرياض"}]')),
  ('jeddah', pg_temp.save('typed', 'اختبار جدة', '[{"text": "جدة"}]')),
  ('abudhabi', pg_temp.save('typed', 'اختبار أبوظبي', '[{"text": "أبوظبي", "aliases": ["أبو ظبي", "Abu Dhabi"]}]')),
  ('wellington', pg_temp.save('typed', 'اختبار ويلينغتون', '[{"text": "ويلينغتون"}]')),
  ('europe', pg_temp.save('top_ten', 'اختبار أوروبا',
    '[{"text":"لندن"},{"text":"باريس"},{"text":"روما"},{"text":"مدريد"},{"text":"برلين"},{"text":"أثينا"},{"text":"موسكو"},{"text":"لشبونة"},{"text":"فيينا"},{"text":"أمستردام"}]'));

create or replace function pg_temp.ok(q text, input text) returns boolean language sql as $$
  select coalesce((select matched from public.match_answer((select id from t where name = q), input)), false)
$$;

select ok(pg_temp.ok('muscat', 'مسقط'), 'exact answer');
select ok(pg_temp.ok('muscat', 'مسقت'), 'one wrong letter in a 4-letter word is accepted');
select ok(not pg_temp.ok('muscat', 'مسكت'), 'two wrong letters in a 4-letter word are rejected');
select ok(pg_temp.ok('riyadh', 'رياض'), 'missing definite article is accepted');
select ok(pg_temp.ok('riyadh', 'الرياظ'), 'ض/ظ mix-up is accepted');
select ok(pg_temp.ok('jeddah', 'جده'), 'taa marbuta written as haa is accepted');
select ok(not pg_temp.ok('jeddah', 'جدا'), 'no mistakes allowed in 3-letter answers');
select ok(pg_temp.ok('abudhabi', 'ابوظبي'), 'hamza ignored');
select ok(pg_temp.ok('abudhabi', 'abu dabi'), 'alias with a typo is accepted');
select ok(pg_temp.ok('wellington', 'ولنغتون'), 'two mistakes in a long word are accepted');
select ok(not pg_temp.ok('muscat', 'القاهرة'), 'a different answer is rejected');
select is((select answer_position from match_answer((select id from t where name = 'europe'), 'مدريت')),
          4, 'top ten finds the right rank despite a typo');

update app_settings set value = '0' where key = 'answer.typo_edit_ratio';
select ok(not pg_temp.ok('muscat', 'مسقت'), 'ratio 0 turns typo tolerance off');
select ok(pg_temp.ok('riyadh', 'رياض'), 'normalisation still applies with ratio 0');

select * from finish();
rollback;
