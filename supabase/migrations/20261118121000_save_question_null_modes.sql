-- admin_save_question: treat a JSON null (or any non-array) mode_ids / answers
-- as empty, so validation reports "no_modes" / "answers_count" instead of
-- failing on a scalar.
create or replace function public.admin_save_question(q jsonb)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  qid uuid := nullif(q ->> 'id', '')::uuid;
  modes uuid[] := case when jsonb_typeof(q -> 'mode_ids') = 'array'
    then array(select jsonb_array_elements_text(q -> 'mode_ids')::uuid)
    else '{}'::uuid[] end;
  answers jsonb := case when jsonb_typeof(q -> 'answers') = 'array'
    then q -> 'answers' else '[]'::jsonb end;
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
         case when jsonb_typeof(a.val -> 'aliases') = 'array'
           then coalesce(array(select btrim(x) from jsonb_array_elements_text(a.val -> 'aliases') x
                               where length(btrim(x)) > 0), '{}')
           else '{}' end
  from jsonb_array_elements(answers) with ordinality as a(val, ord);

  delete from public.question_modes where question_id = qid;
  insert into public.question_modes (question_id, mode_id)
  select qid, m from unnest(modes) as m;

  return qid;
end;
$$;
revoke execute on function public.admin_save_question(jsonb) from public, anon;
