-- Add a shared Custom visibility setting to the existing Customer Shop Controller.
-- Run once in Supabase SQL Editor, after supabase-shop-maintenance.sql.
begin;
alter table public.beadoodle_shop_status
  add column if not exists custom_enabled boolean not null default false;
-- Existing row-level security allows only the Beadoodle owner to update this row.
grant update (custom_enabled) on public.beadoodle_shop_status to authenticated;
commit;
notify pgrst, 'reload schema';
select id, is_open, custom_enabled from public.beadoodle_shop_status where id = 1;
