-- game_use_lifeline: declared variables cannot be qualified with the function
-- name, so "hint"/"removed" are renamed v_hint / v_removed.
create or replace function public.game_use_lifeline(room uuid, lifeline text, target uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := public.require_uid();
  r public.rooms := public.game_require_player(room);
  rr public.room_rounds;
  a public.room_answers;
  l public.lifelines;
  q uuid;
  need_media boolean;
  v_hint jsonb;
  v_removed text[] := '{}';
  my_team int;
begin
  if r.phase <> 'rule' then perform public.room_error('wrong_phase'); end if;
  select * into rr from public.room_rounds where room_id = room and round = r.round;
  select * into l from public.lifelines where key = lifeline;

  insert into public.room_answers (room_id, round, user_id, question_id)
  values (room, r.round, uid, rr.question_id) on conflict do nothing;
  select * into a from public.room_answers where room_id = room and round = r.round and user_id = uid for update;
  if a.lifeline is not null then perform public.room_error('lifeline_used'); end if;
  if not public.game_lifeline_ok(r, rr, uid, lifeline) then perform public.room_error('lifeline_unavailable'); end if;

  if l.affects_others then
    select team into my_team from public.room_players where room_id = room and user_id = uid;
    if target is null or target = uid or not exists (
         select 1 from public.room_players p where p.room_id = room and p.user_id = target and p.status = 'active'
            and (not r.teams_enabled or p.team is distinct from my_team)) then
      perform public.room_error('bad_target');
    end if;
  else
    target := null;
  end if;

  case lifeline
    when 'remove_two' then
      if rr.format_key = 'mcq' then
        v_removed := array(select (o ->> 'id') from jsonb_array_elements(rr.options) o
                          where not (select qa.is_correct from public.question_answers qa where qa.id = (o ->> 'id')::uuid)
                          order by random() limit coalesce((l.params ->> 'remove')::int, 2));
      end if;  -- bluff: applied when the fakes are shown
    when 'extra_time' then
      update public.room_answers set extra_ms = coalesce((l.params ->> 'seconds')::int, 0) * 1000
       where room_id = room and round = r.round and user_id = uid;
    when 'hint' then
      v_hint := case rr.format_key
        when 'typed' then (select jsonb_build_object('kind', 'first_letter', 'text', left(qa.text, 1))
                             from public.question_answers qa where qa.question_id = a.question_id and qa.is_correct
                             order by qa.position limit 1)
        when 'order' then (select jsonb_build_object('kind', 'item', 'id', qa.id, 'text', qa.text, 'position', qa.position)
                             from public.question_answers qa where qa.question_id = a.question_id
                             order by random() limit 1)
        when 'top_ten' then (select jsonb_build_object('kind', 'answer', 'text', qa.text, 'position', qa.position)
                               from public.question_answers qa where qa.question_id = a.question_id and qa.is_correct
                               order by random() limit 1)
      end;
    when 'swap_question' then
      need_media := exists (select 1 from public.rule_addons x
                             where x.key = any (rr.addons) and coalesce((x.params ->> 'requires_media')::boolean, false));
      select id into q from public.game_question_pool(room, rr.category_id, rr.format_key, need_media) as id
       order by random() limit 1;
      if q is null then
        select id into q from public.game_question_pool(room, null, rr.format_key, need_media) as id
         order by random() limit 1;
      end if;
      if q is null then perform public.room_error('no_other_question'); end if;
      update public.room_answers set question_id = q, options = public.game_shuffled_options(q, rr.format_key)
       where room_id = room and round = r.round and user_id = uid;
      perform public.game_count_question(q, 1, 0, 0);
    else
      null;  -- double, second_chance, freeze: applied later
  end case;

  update public.room_answers
     set lifeline = game_use_lifeline.lifeline, lifeline_target = target, hint = v_hint,
         removed = v_removed
   where room_id = room and round = r.round and user_id = uid;
  return jsonb_build_object('result', 'used');
end;
$$;
revoke execute on function public.game_use_lifeline(uuid, text, uuid) from public, anon;
