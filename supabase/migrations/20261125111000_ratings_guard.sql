-- Step 23, batch B3 (fix): rating counters go through the same guarded path
-- as the play counters. The guard lets only counter columns change under
-- app.question_counters, and a normal edit keeps the counters as they are.

create or replace function public.guard_question()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  reviewer boolean := public.has_permission('questions.review');
begin
  if (select auth.uid()) is null then
    return coalesce(new, old);  -- server jobs
  end if;

  if tg_op = 'UPDATE' and current_setting('app.question_counters', true) = 'on' then
    if (to_jsonb(new) - 'times_used' - 'times_answered' - 'times_correct' - 'rating_up' - 'rating_down' - 'updated_at')
       = (to_jsonb(old) - 'times_used' - 'times_answered' - 'times_correct' - 'rating_up' - 'rating_down' - 'updated_at') then
      return new;
    end if;
    raise exception 'counters only' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new.created_by := (select auth.uid());
    if not reviewer then
      new.status := 'pending';
    end if;
    new.times_used := 0;
    new.times_answered := 0;
    new.times_correct := 0;
    new.rating_up := 0;
    new.rating_down := 0;
  elsif tg_op = 'UPDATE' then
    if new.status is distinct from old.status then
      if not reviewer then
        raise exception 'only reviewers can change question status' using errcode = '42501';
      end if;
      new.reviewed_by := (select auth.uid());
      new.reviewed_at := now();
    end if;
    if not reviewer and old.status <> 'pending' then
      raise exception 'only pending questions can be edited without review permission' using errcode = '42501';
    end if;
    new.created_by := old.created_by;
    new.times_used := old.times_used;
    new.times_answered := old.times_answered;
    new.times_correct := old.times_correct;
    new.rating_up := old.rating_up;
    new.rating_down := old.rating_down;
  elsif tg_op = 'DELETE' then
    if old.times_used > 0 then
      raise exception 'question has been played; disable it instead' using errcode = '23503';
    end if;
    return old;
  end if;
  return new;
end;
$$;

create or replace function public.question_rate_one(q uuid, uid uuid, v int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.question_ratings (question_id, user_id, value) values (q, uid, v)
  on conflict (question_id, user_id) do update set value = excluded.value, rated_at = now();
  perform set_config('app.question_counters', 'on', true);
  perform set_config('app.skip_audit', 'on', true);
  update public.questions qq
     set rating_up = (select count(*) from public.question_ratings x where x.question_id = q and x.value = 1),
         rating_down = (select count(*) from public.question_ratings x where x.question_id = q and x.value = -1)
   where qq.id = q;
  perform set_config('app.question_counters', 'off', true);
  perform set_config('app.skip_audit', 'off', true);
end;
$$;
revoke execute on function public.question_rate_one(uuid, uuid, int) from public, anon, authenticated;
