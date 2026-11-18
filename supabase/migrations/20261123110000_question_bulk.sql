-- Question bank, owner's request: filter by mode and level with a count,
-- and act on many questions at once (approve, add/remove a mode, set the
-- level). Both run as the signed-in staff member (security invoker), so the
-- same row rules apply as for single edits: only reviewers approve, writers
-- touch pending questions only, and every change is in the audit log.

-- filters: {status, category_id, format_key, level, mode_id, search}
-- Returns {total, rows: [question + mode_ids]} for one page.
create or replace function public.admin_question_search(filters jsonb, lim int default 50, off int default 0)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with f as (
    select q.* from public.questions q
     where (filters ->> 'status' is null or q.status = filters ->> 'status')
       and (filters ->> 'category_id' is null or q.category_id = (filters ->> 'category_id')::uuid)
       and (filters ->> 'format_key' is null or q.format_key = filters ->> 'format_key')
       and (filters ->> 'level' is null or q.level = (filters ->> 'level')::int)
       and (filters ->> 'mode_id' is null
            or exists (select 1 from public.question_modes m
                        where m.question_id = q.id and m.mode_id = (filters ->> 'mode_id')::uuid))
       and (coalesce(filters ->> 'search', '') = ''
            or strpos(lower(q.prompt), lower(filters ->> 'search')) > 0)
  )
  select jsonb_build_object(
    'total', (select count(*) from f),
    'rows', coalesce((
      select jsonb_agg(to_jsonb(x) || jsonb_build_object('mode_ids', coalesce(
               (select jsonb_agg(m.mode_id) from public.question_modes m where m.question_id = x.id), '[]'::jsonb))
             order by x.created_at desc)
        from (select * from f order by created_at desc limit greatest(lim, 1) offset greatest(off, 0)) x), '[]'::jsonb))
$$;
revoke execute on function public.admin_question_search(jsonb, int, int) from public, anon;

-- action: approve | set_level (value = level) | add_mode / remove_mode
-- (value = mode id). A mode is added only where it allows the question's
-- format; a question never loses its last mode. Returns how many changed.
create or replace function public.admin_questions_bulk(ids uuid[], action text, value text default null)
returns int
language plpgsql
security invoker
set search_path = ''
as $$
declare
  n int := 0;
begin
  if coalesce(array_length(ids, 1), 0) = 0 then return 0; end if;
  case action
    when 'approve' then
      update public.questions set status = 'approved' where id = any (ids) and status <> 'approved';
      get diagnostics n = row_count;
    when 'set_level' then
      if value is null or value !~ '^[0-9]+$' or value::int < 1 then
        raise exception 'bad_level' using errcode = '22023';
      end if;
      update public.questions set level = value::int where id = any (ids) and level <> value::int;
      get diagnostics n = row_count;
    when 'add_mode' then
      insert into public.question_modes (question_id, mode_id)
      select q.id, value::uuid from public.questions q
       where q.id = any (ids)
         and exists (select 1 from public.mode_components c
                      where c.mode_id = value::uuid and c.component_kind = 'format'
                        and c.component_key = q.format_key and c.enabled)
      on conflict do nothing;
      get diagnostics n = row_count;
    when 'remove_mode' then
      delete from public.question_modes qm
       where qm.question_id = any (ids) and qm.mode_id = value::uuid
         and (select count(*) from public.question_modes o where o.question_id = qm.question_id) > 1;
      get diagnostics n = row_count;
    else
      raise exception 'bad_action' using errcode = '22023';
  end case;
  return n;
end;
$$;
revoke execute on function public.admin_questions_bulk(uuid[], text, text) from public, anon;
