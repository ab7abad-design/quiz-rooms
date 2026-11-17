-- Accept small spelling mistakes in typed answers.
-- After Arabic normalisation (normalize_ar), an input matches an answer or
-- one of its aliases when the edit distance (Levenshtein: letters added,
-- removed or changed) is at most floor(length × answer.typo_edit_ratio).
-- Example with 0.25: 3 letters → 0 mistakes, 4–7 → 1, 8–11 → 2.

create extension if not exists fuzzystrmatch with schema extensions;

-- The old similarity setting was never used; one clear setting replaces it.
delete from public.app_settings where key = 'answer.typo_similarity';
insert into public.app_settings (key, value, value_type, section, description, is_public)
values ('answer.typo_edit_ratio', '0.25', 'number', 'answers',
        '{"ar": "نسبة الأخطاء الإملائية المقبولة من طول الجواب (0.25 = خطأ لكل 4 أحرف، و0 = لا أخطاء)"}', false)
on conflict (key) do nothing;

-- Mistakes allowed for a normalised answer of this text.
create or replace function public.allowed_typos(normalized_answer text)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select floor(char_length(coalesce(normalized_answer, ''))
               * (public.setting('answer.typo_edit_ratio') #>> '{}')::numeric)::int
$$;
revoke execute on function public.allowed_typos(text) from public, anon, authenticated;

-- Best matching answer of a question for a player's input.
-- Returns one row (or none): the answer, its position (rank / slot),
-- the distance and whether it was close enough.
-- Internal: game functions call it; staff use admin_try_answer below.
create or replace function public.match_answer(question uuid, input text)
returns table (answer_id uuid, answer_position int, answer_text text, distance int, allowed int, matched boolean)
language sql
stable
security definer
set search_path = ''
as $$
  with given as (select public.normalize_ar(input) as n),
  candidates as (
    select a.id, a.position, a.text, a.is_correct, form
    from public.question_answers a
    cross join lateral unnest(array[a.normalized] || a.normalized_aliases) as form
    where a.question_id = question and form is not null
  ),
  scored as (
    select c.id, c.position, c.text, c.is_correct,
           extensions.levenshtein(g.n, c.form) as d,
           public.allowed_typos(c.form) as ok
    from candidates c, given g
    where g.n is not null
  )
  select id, position, text, d, ok, d <= ok and is_correct
  from scored
  order by (d <= ok and is_correct) desc, d, position
  limit 1
$$;
revoke execute on function public.match_answer(uuid, text) from public, anon, authenticated;

-- Dashboard: lets question writers and reviewers try an answer.
create or replace function public.admin_try_answer(question uuid, input text)
returns table (answer_id uuid, answer_position int, answer_text text, distance int, allowed int, matched boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (public.has_permission('questions.write') or public.has_permission('questions.review')) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return query select * from public.match_answer(question, input);
end;
$$;
revoke execute on function public.admin_try_answer(uuid, text) from public, anon;
