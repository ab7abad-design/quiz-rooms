-- bump_config_version updated its single row without a WHERE clause.
-- Requests from the app and dashboard run with pg_safeupdate, which refuses
-- such updates ("UPDATE requires a WHERE clause"), so every dashboard save
-- on a table with this trigger failed (seen on the compatibility table).
-- The row is the one with id = true.
create or replace function public.bump_config_version()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.config_version set version = version + 1, updated_at = now() where id;
  return null;
end;
$$;
