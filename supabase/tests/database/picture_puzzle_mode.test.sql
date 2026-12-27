-- Tests for the «لغز ترتيب الصورة» (picture_puzzle) mode.
begin;
select plan(12);

select ok(exists (select 1 from public.game_modes where key = 'picture_puzzle' and enabled),
  'picture_puzzle mode exists and is enabled');
select ok(exists (select 1 from public.question_formats where key = 'sliding_puzzle' and enabled),
  'sliding_puzzle format exists and is enabled');
select ok(exists (select 1 from storage.buckets where id = 'puzzle-images' and public),
  'puzzle-images public bucket exists');

-- Solvability checks
select ok(public.game_puzzle_is_solvable(array[0,1,2,3,4,5,6,7,8], 3),
  'solved 3x3 board is solvable');
select ok(not public.game_puzzle_is_solvable(array[1,0,2,3,4,5,6,7,8], 3),
  'single swap 3x3 board is unsolvable');
select ok(public.game_puzzle_is_solvable(public.game_puzzle_shuffle(3, 24), 3),
  'shuffled 3x3 board is solvable');
select ok(public.game_puzzle_shuffle(3, 24) <> array[0,1,2,3,4,5,6,7,8],
  'shuffled 3x3 board is not already solved');

-- Move validation checks
select is(
  (public.game_puzzle_validate_moves(array[0,1,2,3,4,5,8,6,7], array[7,8], 3) ->> 'solved')::boolean,
  true,
  'legal move sequence solves 3x3 board'
);
select is(
  (public.game_puzzle_validate_moves(array[0,1,2,3,4,5,8,6,7], array[0,7], 3) ->> 'valid')::boolean,
  false,
  'illegal non-adjacent move is rejected'
);

-- End-to-end room + round + scoring check
insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111101', 'p1@puzzle.test'),
  ('11111111-1111-1111-1111-111111111102', 'p2@puzzle.test')
on conflict do nothing;

insert into public.puzzle_images (id, title, file_path, difficulty, enabled)
values ('22222222-2222-2222-2222-222222222201', '{"ar": "معلم تجريبي"}', 'test/landmark.png', 1, true);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111101"}', true);

select ok(
  length(public.create_room('picture_puzzle', '{"rounds": 1, "question_time_ms": 30000, "max_players": 4}'::jsonb)) > 0,
  'can create picture_puzzle room without categories'
);

reset role;
do $$
declare
  rid uuid;
  res jsonb;
begin
  select id into rid from public.rooms order by created_at desc limit 1;
  insert into public.room_players (room_id, user_id, display_name, status) values
    (rid, '11111111-1111-1111-1111-111111111101', 'P1', 'active'),
    (rid, '11111111-1111-1111-1111-111111111102', 'P2', 'active');
  update public.rooms set status = 'playing', started_at = now() where id = rid;
  perform public.game_start(rid);
  perform public.game_begin_round(rid, 1);
  perform public.game_open_question(rid);
  -- Force a known 2-move board and make it open right now.
  update public.room_rounds
     set puzzle_board = array[0,1,2,3,4,5,8,6,7],
         opens_at = now() - interval '2 seconds',
         deadline = now() + interval '30 seconds'
   where room_id = rid and round = 1;

  -- P1 solves in 2 moves.
  perform set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111101"}', true);
  res := public.game_answer(rid, '{"moves": [7, 8]}'::jsonb);
  assert res ->> 'result' = 'correct', 'P1 should be correct';

  perform public.game_score_round(rid);
  assert (select points from public.room_answers where room_id = rid and round = 1 and user_id = '11111111-1111-1111-1111-111111111101') = 25,
    'P1 should earn 10 base + 10 speed + 5 moves = 25';
  assert (select points from public.room_answers where room_id = rid and round = 1 and user_id = '11111111-1111-1111-1111-111111111102') = 0,
    'P2 unsolved should earn 0';
end $$;

select is(
  (select points from public.room_answers
    where room_id = (select id from public.rooms order by created_at desc limit 1)
      and round = 1 and user_id = '11111111-1111-1111-1111-111111111101'),
  25,
  'fastest + fewest moves solver gets 25 points'
);
select is(
  (select count(*)::int from public.room_answers
    where room_id = (select id from public.rooms order by created_at desc limit 1)
      and round = 1 and correct),
  1,
  'only solver is marked correct'
);

select * from finish();
rollback;
