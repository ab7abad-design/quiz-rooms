-- Helpers for the admin dashboard (step 13).

-- Staff who manage people may look users up. Emails live in auth.users,
-- which the API cannot read, so these definer functions expose only the
-- columns the dashboard shows, and only to the right permissions.
create or replace function public.admin_can_see_users()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.has_permission('staff.manage')
      or public.has_permission('tiers.grant')
      or public.has_permission('audit.view')
$$;
revoke execute on function public.admin_can_see_users() from public, anon;

create or replace function public.admin_find_users(query text)
returns table (id uuid, email text, display_name text, is_anonymous boolean, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  q text := btrim(coalesce(query, ''));
begin
  if not (public.has_permission('staff.manage') or public.has_permission('tiers.grant')) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if length(q) < 3 then
    return;
  end if;
  return query
    select u.id, u.email::text, p.display_name, u.is_anonymous, u.created_at
    from auth.users u
    left join public.profiles p on p.id = u.id
    where u.email ilike '%' || q || '%'
       or u.id::text = q
       or p.display_name ilike '%' || q || '%'
    order by u.created_at desc
    limit 20;
end;
$$;
revoke execute on function public.admin_find_users(text) from public, anon;

create or replace function public.admin_user_info(ids uuid[])
returns table (id uuid, email text, display_name text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.admin_can_see_users() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return query
    select u.id, u.email::text, p.display_name
    from auth.users u
    left join public.profiles p on p.id = u.id
    where u.id = any (ids);
end;
$$;
revoke execute on function public.admin_user_info(uuid[]) from public, anon;

-- Who last edited a setting or text.
create or replace function public.set_updated_by()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_by := (select auth.uid());
  return new;
end;
$$;
revoke execute on function public.set_updated_by() from public, anon, authenticated;

create trigger app_settings_updated_by before insert or update on public.app_settings
  for each row execute function public.set_updated_by();
create trigger ui_texts_updated_by before insert or update on public.ui_texts
  for each row execute function public.set_updated_by();

-- Never remove the last owner (it would lock everyone out of the dashboard).
create or replace function public.keep_one_owner()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (select 1 from public.app_owners where user_id <> old.user_id) then
    raise exception 'cannot remove the last owner' using errcode = '23514';
  end if;
  return old;
end;
$$;
revoke execute on function public.keep_one_owner() from public, anon, authenticated;

create trigger keep_one_owner before delete on public.app_owners
  for each row execute function public.keep_one_owner();

-- Assigning roles records who did it.
create or replace function public.stamp_staff_member()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.assigned_by := (select auth.uid());
    new.assigned_at := now();
  elsif new.revoked_at is not null and old.revoked_at is null then
    new.revoked_by := (select auth.uid());
  end if;
  return new;
end;
$$;
revoke execute on function public.stamp_staff_member() from public, anon, authenticated;

create trigger stamp_staff_member before insert or update on public.staff_members
  for each row execute function public.stamp_staff_member();
