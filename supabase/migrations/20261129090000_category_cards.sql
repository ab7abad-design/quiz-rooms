-- Step 23, A3: the waiting room's category cards. Each category gets an
-- info text (ⓘ) and a picture, both set in the dashboard.
-- * question_categories.description: the info text.
-- * Pictures go to app-assets/categories/; whoever manages the bank may
--   upload there (only that folder), not just settings managers.

alter table public.question_categories add column description jsonb not null default '{}'::jsonb;

create policy app_assets_categories_write on storage.objects for insert to authenticated
  with check (bucket_id = 'app-assets' and name like 'categories/%' and public.has_permission('bank.manage'));
create policy app_assets_categories_update on storage.objects for update to authenticated
  using (bucket_id = 'app-assets' and name like 'categories/%' and public.has_permission('bank.manage'));
create policy app_assets_categories_delete on storage.objects for delete to authenticated
  using (bucket_id = 'app-assets' and name like 'categories/%' and public.has_permission('bank.manage'));
