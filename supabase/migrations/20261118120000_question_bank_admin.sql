-- Step 14: question bank management from the dashboard.

-- Uploaded media records who uploaded it.
create or replace function public.stamp_media()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.uploaded_by := (select auth.uid());
  return new;
end;
$$;
revoke execute on function public.stamp_media() from public, anon, authenticated;
create trigger stamp_media before insert on public.media
  for each row execute function public.stamp_media();

-- Question counts per category and status (for the bank tree and filters).
create or replace function public.admin_bank_counts()
returns table (category_id uuid, status text, n bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (public.has_permission('questions.write')
          or public.has_permission('questions.review')
          or public.has_permission('bank.manage')) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return query
    select q.category_id, q.status, count(*)
    from public.questions q
    group by q.category_id, q.status;
end;
$$;
revoke execute on function public.admin_bank_counts() from public, anon;

-- Checks a question's answers against its format's rules (numbers come from
-- question_formats.params). Raises 22023 with a short reason code the
-- dashboard translates: answers_count, one_correct, empty_text,
-- unknown_format, no_modes, mode_format.
create or replace function public.validate_question(format_key text, answers jsonb, mode_ids uuid[])
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  p jsonb;
  n int := jsonb_array_length(coalesce(answers, '[]'::jsonb));
  correct int;
  m uuid;
begin
  select params into p from public.question_formats f where f.key = format_key;
  if p is null then
    raise exception 'unknown_format' using errcode = '22023';
  end if;

  if exists (select 1 from jsonb_array_elements(answers) a
             where length(btrim(coalesce(a ->> 'text', ''))) = 0) then
    raise exception 'empty_text' using errcode = '22023';
  end if;

  select count(*) into correct from jsonb_array_elements(answers) a
   where coalesce((a ->> 'is_correct')::boolean, true);

  case format_key
    when 'top_ten' then
      if n <> (p ->> 'answers')::int then
        raise exception 'answers_count' using errcode = '22023';
      end if;
    when 'order' then
      if n < (p ->> 'min_items')::int or n > (p ->> 'max_items')::int then
        raise exception 'answers_count' using errcode = '22023';
      end if;
    when 'mcq' then
      if n <> (p ->> 'options')::int then
        raise exception 'answers_count' using errcode = '22023';
      end if;
      if correct <> 1 then
        raise exception 'one_correct' using errcode = '22023';
      end if;
    else
      -- typed, bluff and any format with one correct answer (plus aliases)
      if n <> 1 then
        raise exception 'answers_count' using errcode = '22023';
      end if;
  end case;

  if coalesce(array_length(mode_ids, 1), 0) = 0 then
    raise exception 'no_modes' using errcode = '22023';
  end if;
  foreach m in array mode_ids loop
    if not exists (select 1 from public.mode_components c
                    where c.mode_id = m and c.component_kind = 'format'
                      and c.component_key = format_key and c.enabled) then
      raise exception 'mode_format' using errcode = '22023';
    end if;
  end loop;
end;
$$;

-- Saves a question with its answers and modes in one transaction.
-- Runs as the caller (security invoker), so row-level security and the
-- question guard decide what the caller may do.
-- q = {id?, category_id, format_key, level, prompt, media_id?, media_note?,
--      mode_ids: [uuid], answers: [{text, aliases: [text], is_correct}]}
-- Answer order in the array is the position (rank / correct order / slot).
create or replace function public.admin_save_question(q jsonb)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  qid uuid := nullif(q ->> 'id', '')::uuid;
  modes uuid[] := array(select jsonb_array_elements_text(coalesce(q -> 'mode_ids', '[]'::jsonb))::uuid);
  answers jsonb := coalesce(q -> 'answers', '[]'::jsonb);
begin
  perform public.validate_question(q ->> 'format_key', answers, modes);

  if qid is null then
    insert into public.questions (category_id, format_key, level, prompt, media_id, media_note)
    values ((q ->> 'category_id')::uuid, q ->> 'format_key', coalesce((q ->> 'level')::int, 1),
            q ->> 'prompt', nullif(q ->> 'media_id', '')::uuid, nullif(btrim(q ->> 'media_note'), ''))
    returning id into qid;
  else
    update public.questions set
      category_id = (q ->> 'category_id')::uuid,
      format_key  = q ->> 'format_key',
      level       = coalesce((q ->> 'level')::int, 1),
      prompt      = q ->> 'prompt',
      media_id    = nullif(q ->> 'media_id', '')::uuid,
      media_note  = nullif(btrim(q ->> 'media_note'), '')
    where id = qid;
    if not found then
      raise exception 'not allowed' using errcode = '42501';
    end if;
  end if;

  delete from public.question_answers where question_id = qid;
  insert into public.question_answers (question_id, position, text, is_correct, aliases)
  select qid, a.ord::int, btrim(a.val ->> 'text'),
         coalesce((a.val ->> 'is_correct')::boolean, true),
         coalesce(array(select btrim(x) from jsonb_array_elements_text(coalesce(a.val -> 'aliases', '[]'::jsonb)) x
                        where length(btrim(x)) > 0), '{}')
  from jsonb_array_elements(answers) with ordinality as a(val, ord);

  delete from public.question_modes where question_id = qid;
  insert into public.question_modes (question_id, mode_id)
  select qid, m from unnest(modes) as m;

  return qid;
end;
$$;
revoke execute on function public.admin_save_question(jsonb) from public, anon;
