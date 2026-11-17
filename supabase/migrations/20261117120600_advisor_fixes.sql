-- Fixes from the Supabase database advisor.

-- 1) Trigger functions are never called directly: close them to API roles.
--    (Triggers still fire; EXECUTE is not checked when a trigger runs.)
revoke execute on function public.audit_row()           from public, anon, authenticated;
revoke execute on function public.bump_config_version() from public, anon, authenticated;
revoke execute on function public.guard_profile()       from public, anon, authenticated;
revoke execute on function public.guard_question()      from public, anon, authenticated;
revoke execute on function public.handle_new_user()     from public, anon, authenticated;
revoke execute on function public.check_component_key() from public, anon, authenticated;
revoke execute on function public.set_updated_at()      from public, anon, authenticated;

-- 2) Signed-out visitors have no permissions to ask about.
--    has_permission() stays callable by anon: read policies for anon use it.
revoke execute on function public.is_owner()        from public, anon;
revoke execute on function public.my_permissions()  from public, anon;
grant  execute on function public.is_owner()        to authenticated;
grant  execute on function public.my_permissions()  to authenticated;

-- 3) Split every "for all" write policy into insert / update / delete so a
--    SELECT is checked against one policy only (faster, same rules).
do $$
declare
  p record;
  base text;
begin
  for p in
    select tablename, policyname, roles, qual, with_check
    from pg_policies
    where schemaname = 'public' and cmd = 'ALL'
  loop
    base := regexp_replace(p.policyname, '_write$', '');
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
    execute format('create policy %I on public.%I for insert to %s with check (%s)',
                   base || '_insert', p.tablename, array_to_string(p.roles, ', '), coalesce(p.with_check, p.qual));
    execute format('create policy %I on public.%I for update to %s using (%s) with check (%s)',
                   base || '_update', p.tablename, array_to_string(p.roles, ', '), p.qual, coalesce(p.with_check, p.qual));
    execute format('create policy %I on public.%I for delete to %s using (%s)',
                   base || '_delete', p.tablename, array_to_string(p.roles, ', '), p.qual);
  end loop;
end;
$$;
