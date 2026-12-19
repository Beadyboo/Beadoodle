-- Run this once in Supabase Dashboard > SQL Editor for the Beadoodle project.
-- Public visitors may view active products and insert pending orders only.
-- Only a signed-in owner may view/update orders or manage the catalog.

create table if not exists public.products (
  id text primary key,
  name text not null check (char_length(name) between 1 and 120),
  category text not null default 'Beaded keychains',
  description text not null default '',
  price numeric(10,2) not null check (price >= 0),
  stock integer not null default 0 check (stock >= 0),
  status text not null default 'Draft' check (status in ('Active','Draft','Archived')),
  created timestamptz not null default now()
);

create table if not exists public.orders (
  id text primary key,
  code text not null unique,
  date date not null default current_date,
  customer text not null check (char_length(customer) between 1 and 120),
  contact text not null check (char_length(contact) between 3 and 80),
  email text not null default '',
  address text not null check (char_length(address) between 5 and 500),
  line_items jsonb not null default '[]'::jsonb,
  items text not null check (char_length(items) between 1 and 1200),
  quantity integer not null check (quantity between 1 and 100),
  total numeric(10,2) not null check (total >= 0),
  payment text not null default 'Pending' check (payment in ('Pending','Paid','Refunded')),
  fulfillment text not null default 'Received' check (fulfillment in ('Received','Making','Ready','Shipped','Completed','Cancelled')),
  stock_deducted boolean not null default false,
  courier text not null default '',
  tracking_number text not null default '',
  notes text not null default '',
  source text not null default 'Beadoodle customer shop',
  created timestamptz not null default now()
);

create or replace function public.beadoodle_set_order_totals()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  matched_count integer;
  requested_count integer;
  calculated_total numeric(10,2);
  calculated_quantity integer;
  calculated_items text;
begin
  if new.source <> 'Beadoodle customer shop' then
    return new;
  end if;
  if jsonb_typeof(new.line_items) <> 'array'
     or jsonb_array_length(new.line_items) < 1
     or jsonb_array_length(new.line_items) > 20 then
    raise exception 'Invalid order items';
  end if;
  requested_count := jsonb_array_length(new.line_items);
  select count(*), coalesce(sum(p.price * (li->>'quantity')::integer),0),
         coalesce(sum((li->>'quantity')::integer),0),
         string_agg(p.name || ' × ' || (li->>'quantity'), ', ')
    into matched_count, calculated_total, calculated_quantity, calculated_items
    from jsonb_array_elements(new.line_items) li
    join public.products p on p.id = li->>'id' and p.status = 'Active'
   where (li->>'quantity') ~ '^[1-9][0-9]*$'
     and (li->>'quantity')::integer <= 100;
  if matched_count <> requested_count or calculated_quantity < 1 then
    raise exception 'A product is unavailable or an item quantity is invalid';
  end if;
  new.total := calculated_total;
  new.quantity := calculated_quantity;
  new.items := calculated_items;
  return new;
end;
$$;

drop trigger if exists beadoodle_order_total_trigger on public.orders;
create trigger beadoodle_order_total_trigger
before insert on public.orders
for each row execute function public.beadoodle_set_order_totals();
revoke all on function public.beadoodle_set_order_totals() from public, anon, authenticated;

alter table public.products enable row level security;
alter table public.orders enable row level security;

grant select on public.products to anon;
grant insert on public.orders to anon;
grant select, insert, update on public.products to authenticated;
grant select, insert, update on public.orders to authenticated;

drop policy if exists "Anyone can view active Beadoodle products" on public.products;
create policy "Anyone can view active Beadoodle products" on public.products
  for select to anon using (status = 'Active');

drop policy if exists "Owner can manage Beadoodle products" on public.products;
create policy "Owner can manage Beadoodle products" on public.products
  for all to authenticated using (true) with check (true);

drop policy if exists "Customers can submit pending Beadoodle orders" on public.orders;
create policy "Customers can submit pending Beadoodle orders" on public.orders
  for insert to anon with check (
    payment = 'Pending'
    and fulfillment = 'Received'

  );

drop policy if exists "Owner can view Beadoodle orders" on public.orders;
create policy "Owner can view Beadoodle orders" on public.orders
  for select to authenticated using (true);

drop policy if exists "Owner can add Beadoodle orders" on public.orders;
create policy "Owner can add Beadoodle orders" on public.orders
  for insert to authenticated with check (true);

drop policy if exists "Owner can update Beadoodle orders" on public.orders;
create policy "Owner can update Beadoodle orders" on public.orders
  for update to authenticated using (true) with check (true);


-- Customer order lookup: return only progress and shipment details for an exact order number.
create or replace function public.beadoodle_lookup_order(p_code text)
returns jsonb
language sql
security definer
set search_path = ''
stable
as $$
  select jsonb_build_object('code', o.code, 'fulfillment', o.fulfillment, 'courier', o.courier, 'tracking_number', o.tracking_number)
  from public.orders as o
  where upper(o.code) = upper(trim(p_code))
  limit 1;
$$;
revoke all on function public.beadoodle_lookup_order(text) from public;
grant execute on function public.beadoodle_lookup_order(text) to anon, authenticated;



-- Beadoodle inventory and demo products migration
-- Run once in Supabase Dashboard > SQL Editor.
-- Private bookkeeping fields for seller-side profit tracking.
alter table public.orders add column if not exists item_cost numeric(10,2) not null default 0 check (item_cost >= 0);
alter table public.orders add column if not exists item_cost_entered boolean not null default false;
-- Customer order stock decreases only when the owner marks payment Paid.

alter table public.orders
  add column if not exists stock_deducted boolean not null default false;

-- Existing paid orders are treated as already handled; this migration does not alter current inventory.
update public.orders
   set stock_deducted = true
 where payment = 'Paid'
   and source = 'Beadoodle customer shop'
   and stock_deducted = false;

create or replace function public.beadoodle_deduct_stock_when_paid()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  item record;
  product public.products%rowtype;
begin
  if old.payment = 'Paid' or new.payment <> 'Paid'
     or new.source <> 'Beadoodle customer shop'
     or new.stock_deducted then
    return new;
  end if;

  if jsonb_typeof(new.line_items) is distinct from 'array'
     or jsonb_array_length(new.line_items) < 1 then
    raise exception 'Cannot deduct stock: this order has no product details';
  end if;

  -- Lock each product in a stable order so simultaneous paid orders cannot oversell it.
  for item in
    select li.value->>'id' as product_id,
           sum((li.value->>'quantity')::integer)::integer as quantity
      from jsonb_array_elements(new.line_items) as li(value)
     group by li.value->>'id'
     order by li.value->>'id'
  loop
    select * into product
      from public.products
     where id = item.product_id
     for update;

    if not found or product.status <> 'Active' or product.stock < item.quantity then
      raise exception 'Not enough stock for one or more keychains; payment was not marked Paid';
    end if;

    update public.products
       set stock = stock - item.quantity
     where id = item.product_id;
  end loop;

  new.stock_deducted := true;
  return new;
end;
$$;

revoke all on function public.beadoodle_deduct_stock_when_paid() from public;

drop trigger if exists beadoodle_deduct_stock_when_paid_trigger on public.orders;
create trigger beadoodle_deduct_stock_when_paid_trigger
before update of payment on public.orders
for each row execute function public.beadoodle_deduct_stock_when_paid();

-- Clearly named demo products, each with 10 units of demo inventory.
insert into public.products (id, name, category, description, price, stock, status)
values
  ('beadoodle-demo-daisy', 'DEMO · Daisy Daydream', 'Flower friends', 'Demo listing only — replace or archive when your real products are ready.', 16.00, 10, 'Active'),
  ('beadoodle-demo-cherry', 'DEMO · Cherry Sweetheart', 'Fruit & treats', 'Demo listing only — replace or archive when your real products are ready.', 18.00, 10, 'Active')
on conflict (id) do nothing;

-- For an existing project, apply this block after granting the owner
-- beadoodle_order_admin: true in that user's Supabase app_metadata.
grant delete on public.orders to authenticated;
drop policy if exists "Seller can delete orders without stock deductions" on public.orders;
create policy "Seller can delete orders without stock deductions" on public.orders
  for delete to authenticated
  using (stock_deducted is false
    and auth.jwt() -> 'app_metadata' @> '{"beadoodle_order_admin": true}'::jsonb);
