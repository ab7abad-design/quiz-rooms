-- Step 23, after batch B5: fixes from the Supabase advisor.
-- * One permissive read rule per table: the staff write rules no longer
--   cover SELECT (they were "for all", overlapping the read rule).
-- * rls_auto_enable (Supabase's event-trigger function that turns RLS on for
--   new tables) is not an API: nobody calls it directly.

drop policy theme_palettes_write on public.theme_palettes;
create policy theme_palettes_insert on public.theme_palettes for insert to authenticated
  with check (public.has_permission('settings.manage'));
create policy theme_palettes_update on public.theme_palettes for update to authenticated
  using (public.has_permission('settings.manage')) with check (public.has_permission('settings.manage'));
create policy theme_palettes_delete on public.theme_palettes for delete to authenticated
  using (public.has_permission('settings.manage'));

drop policy avatar_parts_write on public.avatar_parts;
create policy avatar_parts_insert on public.avatar_parts for insert to authenticated
  with check (public.has_permission('settings.manage'));
create policy avatar_parts_update on public.avatar_parts for update to authenticated
  using (public.has_permission('settings.manage')) with check (public.has_permission('settings.manage'));
create policy avatar_parts_delete on public.avatar_parts for delete to authenticated
  using (public.has_permission('settings.manage'));

revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
