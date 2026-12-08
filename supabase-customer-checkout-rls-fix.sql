-- Restore public customer checkout permissions for Beadoodle orders.
-- Table constraints and the order trigger validate customer details, quantities and totals.
grant insert on public.orders to anon, authenticated;

drop policy if exists "Customers can submit pending Beadoodle orders" on public.orders;
create policy "Customers can submit pending Beadoodle orders" on public.orders
  for insert to anon with check (
    payment = 'Pending'
    and fulfillment = 'Received'
  );
