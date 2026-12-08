-- Beadoodle customer order lookup migration
-- Run this in Supabase Dashboard > SQL Editor after the original Beadoodle schema.
-- Public lookup reveals only the order number, fulfillment status, and shipment tracking fields.

alter table public.orders
  add column if not exists courier text not null default '',
  add column if not exists tracking_number text not null default '';

create or replace function public.beadoodle_lookup_order(p_code text)
returns jsonb
language sql
security definer
set search_path = ''
stable
as $$
  select jsonb_build_object(
    'code', o.code,
    'fulfillment', o.fulfillment,
    'courier', o.courier,
    'tracking_number', o.tracking_number
  )
  from public.orders as o
  where upper(o.code) = upper(trim(p_code))
  limit 1;
$$;

revoke all on function public.beadoodle_lookup_order(text) from public;
grant execute on function public.beadoodle_lookup_order(text) to anon, authenticated;
