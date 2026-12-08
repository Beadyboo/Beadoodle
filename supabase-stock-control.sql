-- Beadoodle inventory and demo products migration
-- Run once in Supabase Dashboard > SQL Editor.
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
