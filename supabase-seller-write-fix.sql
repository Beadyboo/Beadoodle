-- Fix Seller Centre order saves for authenticated owner sessions.
-- Seller Centre uses POST ... on_conflict (upsert), which requires INSERT permission.
-- The current schema already allows authenticated users to read and update orders.
grant insert on public.orders to authenticated;

drop policy if exists "Owner can add Beadoodle orders" on public.orders;
create policy "Owner can add Beadoodle orders" on public.orders
  for insert to authenticated with check (true);
