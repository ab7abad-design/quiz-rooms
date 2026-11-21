-- Step 23, batch B1: the kicked-player text now covers the host's kick too.
-- Only replaces the old default; an edited text in the dashboard is kept.
update public.ui_texts set value = 'أُخرجت من هذه الغرفة.'
 where key = 'room.kicked' and locale = 'ar' and value = 'طُردت من الغرفة بالتصويت.';
delete from public.ui_texts where key = 'room.kicked_by_host' and locale = 'ar';
