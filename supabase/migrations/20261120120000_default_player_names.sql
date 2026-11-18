-- Every account gets a default name ("لاعب 1024") so it can chat right away.
-- The prefix is a dashboard setting; the number is sequential and unique.
-- Emails are never used as names (they would be shown to other players).

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('accounts.default_name_prefix', '"لاعب"', 'text', 'accounts',
   '{"ar": "بداية الاسم التلقائي للحسابات الجديدة، يتبعها رقم (مثل: لاعب 1024)"}', false)
on conflict (key) do nothing;

create sequence public.player_number_seq start 1001;
revoke all on sequence public.player_number_seq from public, anon, authenticated;

create or replace function public.default_player_name()
returns text
language sql
volatile
security definer
set search_path = ''
as $$
  select left(
    coalesce(nullif(btrim(public.setting('accounts.default_name_prefix') #>> '{}'), ''), 'لاعب')
      || ' ' || nextval('public.player_number_seq'),
    40);
$$;
revoke execute on function public.default_player_name() from public, anon, authenticated;

create or replace function public.profile_default_name()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.display_name is null or btrim(new.display_name) = '' then
    new.display_name := public.default_player_name();
  end if;
  return new;
end;
$$;
revoke execute on function public.profile_default_name() from public, anon, authenticated;

create trigger profiles_default_name before insert on public.profiles
  for each row execute function public.profile_default_name();

-- Existing accounts without a name, oldest first.
do $$
declare r record;
begin
  for r in select p.id from public.profiles p
            join auth.users u on u.id = p.id
           where p.display_name is null
           order by u.created_at
  loop
    update public.profiles set display_name = public.default_player_name() where id = r.id;
  end loop;
end;
$$;
