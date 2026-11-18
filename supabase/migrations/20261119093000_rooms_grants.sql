-- Room helpers are only for signed-in players (guests included); signed-out
-- callers have no room to belong to.
revoke execute on function public.room_member(uuid) from public, anon;
revoke execute on function public.room_topic_member() from public, anon;
grant execute on function public.room_member(uuid) to authenticated;
grant execute on function public.room_topic_member() to authenticated;
