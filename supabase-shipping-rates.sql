-- Applied to the Beadoodle production project on 2026-12-21.
begin;
create table public.beadoodle_shipping_rates (
  id integer primary key check (id = 1),
  peninsular numeric(8,2) not null check (peninsular between 0 and 9999.99),
  east numeric(8,2) not null check (east between 0 and 9999.99)
);
alter table public.beadoodle_shipping_rates enable row level security;
revoke all on public.beadoodle_shipping_rates from anon, authenticated;
grant select on public.beadoodle_shipping_rates to anon, authenticated;
grant insert, update on public.beadoodle_shipping_rates to authenticated;
create policy shipping_rates_read on public.beadoodle_shipping_rates for select to anon, authenticated using (true);
create policy shipping_rates_insert on public.beadoodle_shipping_rates for insert to authenticated with check ((auth.jwt()->'app_metadata') @> '{"beadoodle_order_admin":true}'::jsonb);
create policy shipping_rates_update on public.beadoodle_shipping_rates for update to authenticated using ((auth.jwt()->'app_metadata') @> '{"beadoodle_order_admin":true}'::jsonb) with check ((auth.jwt()->'app_metadata') @> '{"beadoodle_order_admin":true}'::jsonb);
alter table public.orders add column delivery_region text check (delivery_region in ('peninsular','east')), add column delivery_fee numeric(8,2) check (delivery_fee between 0 and 9999.99);
create function public.beadoodle_apply_delivery_fee() returns trigger language plpgsql set search_path = '' as $
declare
  rates public.beadoodle_shipping_rates%rowtype;
  fee numeric(8,2);
  saved public.orders%rowtype;
begin
  if new.source is distinct from 'Beadoodle customer shop' then return new; end if;
  if current_user = 'authenticated' then
    select * into saved from public.orders where id = new.id;
    if found then
      new.delivery_region := saved.delivery_region;
      new.delivery_fee := saved.delivery_fee;
      new.total := saved.total;
      return new;
    end if;
  end if;
  select * into rates from public.beadoodle_shipping_rates where id = 1;
  if not found then
    new.delivery_region := null;
    new.delivery_fee := null;
    return new;
  end if;
  fee := case new.delivery_region when 'peninsular' then rates.peninsular when 'east' then rates.east end;
  if fee is null or new.delivery_fee is distinct from fee then
    raise exception 'Delivery rates changed or delivery region is missing';
  end if;
  new.delivery_fee := fee;
  new.total := new.total + fee;
  return new;
end;
$;
create trigger zz_beadoodle_apply_delivery_fee before insert on public.orders for each row execute function public.beadoodle_apply_delivery_fee();
notify pgrst, 'reload schema';
commit;
