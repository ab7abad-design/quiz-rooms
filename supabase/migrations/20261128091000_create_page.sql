-- Step 23, A2: the create page offers question times as a row of choices.
insert into public.app_settings (key, value, value_type, section, description, is_public) values
  ('room.question_time_choices_ms', '[10000, 20000, 30000, 45000]', 'json', 'rooms',
   '{"ar": "أوقات السؤال التي يختار منها صاحب الغرفة (بالملي ثانية)"}', true)
on conflict (key) do nothing;
