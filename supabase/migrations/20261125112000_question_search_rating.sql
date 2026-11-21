-- Step 23, batch B3: the dashboard can list questions by players' ratings.
-- filters.sort = 'weak' puts the worst rated first (👎 minus 👍), else newest.
create or replace function public.admin_question_search(filters jsonb, lim int default 50, off int default 0)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with f as (
    select q.*,
           case when filters ->> 'sort' = 'weak' then (q.rating_down - q.rating_up)::numeric
                else extract(epoch from q.created_at) end as sort_key
      from public.questions q
     where (filters ->> 'status' is null or q.status = filters ->> 'status')
       and (filters ->> 'category_id' is null or q.category_id = (filters ->> 'category_id')::uuid)
       and (filters ->> 'format_key' is null or q.format_key = filters ->> 'format_key')
       and (filters ->> 'level' is null or q.level = (filters ->> 'level')::int)
       and (filters ->> 'mode_id' is null
            or exists (select 1 from public.question_modes m
                        where m.question_id = q.id and m.mode_id = (filters ->> 'mode_id')::uuid))
       and (coalesce(filters ->> 'search', '') = ''
            or strpos(lower(q.prompt), lower(filters ->> 'search')) > 0)
       and (filters ->> 'sort' is distinct from 'weak' or q.rating_down > 0)
  )
  select jsonb_build_object(
    'total', (select count(*) from f),
    'rows', coalesce((
      select jsonb_agg((to_jsonb(x) - 'sort_key') || jsonb_build_object('mode_ids', coalesce(
               (select jsonb_agg(m.mode_id) from public.question_modes m where m.question_id = x.id), '[]'::jsonb))
             order by x.sort_key desc, x.created_at desc)
        from (select * from f order by sort_key desc, created_at desc
               limit greatest(lim, 1) offset greatest(off, 0)) x), '[]'::jsonb))
$$;
revoke execute on function public.admin_question_search(jsonb, int, int) from public, anon;
