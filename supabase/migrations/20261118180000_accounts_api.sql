-- Step 16 (accounts): the player's own account page, profile edits,
-- custom photos for registered players, and moving a guest's stats into an
-- existing account when they sign in on it.

insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('account.visible_stats', '["matches", "wins", "correct_pct", "best_mode", "best_category"]', 'json', 'accounts',
   '{"ar": "الإحصائيات الظاهرة في حسابي: matches, wins, correct_pct, best_mode, best_category"}', true),
  ('profile.name_max_length', '20', 'int', 'accounts', '{"ar": "أقصى طول لاسم اللاعب"}', true),
  ('media.avatar_max_bytes', '1048576', 'int', 'media', '{"ar": "أقصى حجم للصورة الشخصية"}', true),
  ('auth.google_enabled', 'false', 'bool', 'accounts', '{"ar": "زر الدخول بـ Google"}', true),
  ('auth.apple_enabled', 'false', 'bool', 'accounts', '{"ar": "زر الدخول بـ Apple"}', true),
  ('guest.handoff_minutes', '10', 'int', 'accounts', '{"ar": "صلاحية نقل إحصائيات الزائر عند الدخول لحساب موجود (دقائق)"}', false)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Custom profile photos: registered players only, in their own folder.
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public) values ('avatars', 'avatars', true)
on conflict (id) do nothing;

create or replace function public.is_registered()
returns boolean
language sql
stable
set search_path = ''
as $$
  select (select auth.uid()) is not null
     and coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) = false
$$;

create policy avatars_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and public.is_registered()
              and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy avatars_update on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy avatars_delete on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ---------------------------------------------------------------------------
-- The account page in one call.
-- ---------------------------------------------------------------------------
create or replace function public.my_account()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  visible jsonb := public.setting('account.visible_stats');
  s public.player_stats;
  best_mode jsonb;
  best_cat jsonb;
  stats jsonb := '{}'::jsonb;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  select * into s from public.player_stats where user_id = uid;

  select m.name into best_mode
    from public.player_stats_breakdown b join public.game_modes m on m.id = b.mode_id
   where b.user_id = uid group by m.id, m.name
   order by sum(b.answers_correct) desc limit 1;
  select c.name into best_cat
    from public.player_stats_breakdown b join public.question_categories c on c.id = b.category_id
   where b.user_id = uid group by c.id, c.name
   order by sum(b.answers_correct) desc limit 1;

  if visible ? 'matches' then stats := stats || jsonb_build_object('matches', coalesce(s.matches, 0)); end if;
  if visible ? 'wins' then stats := stats || jsonb_build_object('wins', coalesce(s.wins, 0)); end if;
  if visible ? 'correct_pct' then
    stats := stats || jsonb_build_object('correct_pct',
      case when coalesce(s.answers_total, 0) = 0 then null
           else round(100.0 * s.answers_correct / s.answers_total) end);
  end if;
  if visible ? 'best_mode' then stats := stats || jsonb_build_object('best_mode', best_mode); end if;
  if visible ? 'best_category' then stats := stats || jsonb_build_object('best_category', best_cat); end if;

  return jsonb_build_object(
    'id', uid,
    'is_guest', not public.is_registered(),
    'email', (select email from auth.users where id = uid),
    'profile', (select to_jsonb(p) - 'created_at' - 'updated_at' from public.profiles p where p.id = uid),
    'settings', (select to_jsonb(ps) - 'user_id' - 'updated_at' - 'last_seen_at'
                   from public.profile_settings ps where ps.user_id = uid),
    'tier', public.my_tier(),
    'stats', stats,
    'matches_played', coalesce(s.matches, 0)
  );
end;
$$;
revoke execute on function public.my_account() from public, anon;

-- Name and ready-made avatar; the custom photo path is set after upload.
create or replace function public.update_my_profile(
  display_name text default null,
  avatar_id uuid default null,
  custom_avatar_path text default null,
  clear_custom_avatar boolean default false
)
returns void
language plpgsql
-- Definer: reads app_settings via public.setting(). It only ever updates
-- the caller's own row, and guard_profile still blocks guest photos.
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  max_len int := (public.setting('profile.name_max_length') #>> '{}')::int;
  name text := nullif(btrim(regexp_replace(coalesce(display_name, ''), '\s+', ' ', 'g')), '');
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if display_name is not null and (name is null or char_length(name) > max_len) then
    raise exception 'name_length' using errcode = '22023';
  end if;
  if custom_avatar_path is not null and custom_avatar_path not like uid::text || '/%' then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  update public.profiles p set
    display_name = coalesce(name, p.display_name),
    avatar_id = coalesce(update_my_profile.avatar_id, p.avatar_id),
    custom_avatar_path = case
      when clear_custom_avatar then null
      else coalesce(update_my_profile.custom_avatar_path, p.custom_avatar_path) end
  where p.id = uid;
end;
$$;
revoke execute on function public.update_my_profile(text, uuid, text, boolean) from public, anon;

-- ---------------------------------------------------------------------------
-- Guest → existing account. Linking a guest to a new Google/Apple identity
-- keeps the same user id, so nothing moves. But if that Google account
-- already has a player, the app signs in to it instead; the guest's stats
-- then move with a one-time handoff token created while still a guest.
-- ---------------------------------------------------------------------------
create table public.guest_handoffs (
  token      text primary key,
  guest_id   uuid not null references auth.users (id) on delete cascade,
  expires_at timestamptz not null,
  claimed_by uuid references auth.users (id) on delete set null,
  claimed_at timestamptz
);
alter table public.guest_handoffs enable row level security;
-- No policies: only the two functions below touch it.

create or replace function public.create_guest_handoff()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  t text := encode(extensions.gen_random_bytes(24), 'hex');
begin
  if uid is null or public.is_registered() then
    raise exception 'only guests can hand off' using errcode = '42501';
  end if;
  insert into public.guest_handoffs (token, guest_id, expires_at)
  values (t, uid, now() + make_interval(mins => (public.setting('guest.handoff_minutes') #>> '{}')::int));
  return t;
end;
$$;
revoke execute on function public.create_guest_handoff() from public, anon;

create or replace function public.claim_guest_handoff(handoff_token text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  h public.guest_handoffs;
begin
  if uid is null or not public.is_registered() then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  select * into h from public.guest_handoffs
   where token = handoff_token and claimed_at is null and expires_at > now()
   for update;
  if not found or h.guest_id = uid then
    return false;
  end if;

  update public.player_stats t set
    matches = t.matches + g.matches,
    wins = t.wins + g.wins,
    answers_total = t.answers_total + g.answers_total,
    answers_correct = t.answers_correct + g.answers_correct
  from public.player_stats g
  where t.user_id = uid and g.user_id = h.guest_id;

  insert into public.player_stats_breakdown (user_id, mode_id, category_id, matches, answers_total, answers_correct)
  select uid, mode_id, category_id, matches, answers_total, answers_correct
  from public.player_stats_breakdown where user_id = h.guest_id
  on conflict (user_id, mode_id, category_id) do update set
    matches = public.player_stats_breakdown.matches + excluded.matches,
    answers_total = public.player_stats_breakdown.answers_total + excluded.answers_total,
    answers_correct = public.player_stats_breakdown.answers_correct + excluded.answers_correct;

  -- The guest keeps nothing, so a second claim cannot count twice.
  update public.player_stats set matches = 0, wins = 0, answers_total = 0, answers_correct = 0
   where user_id = h.guest_id;
  delete from public.player_stats_breakdown where user_id = h.guest_id;

  update public.guest_handoffs set claimed_by = uid, claimed_at = now() where token = handoff_token;
  return true;
end;
$$;
revoke execute on function public.claim_guest_handoff(text) from public, anon;

-- The app reports it is alive (absence detection in rooms uses this too).
create or replace function public.touch_last_seen()
returns void
language sql
security definer
set search_path = ''
as $$
  update public.profile_settings set last_seen_at = now() where user_id = (select auth.uid())
$$;
revoke execute on function public.touch_last_seen() from public, anon;
