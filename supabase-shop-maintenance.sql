begin;
create table if not exists public.beadoodle_shop_status (
  id integer primary key check (id = 1),
  is_open boolean not null default true
);
insert into public.beadoodle_shop_status (id) values (1) on conflict (id) do nothing;
alter table public.beadoodle_shop_status enable row level security;
revoke all on public.beadoodle_shop_status from public, anon, authenticated;
grant select on public.beadoodle_shop_status to anon, authenticated;
grant update (is_open) on public.beadoodle_shop_status to authenticated;
drop policy if exists shop_status_read on public.beadoodle_shop_status;
create policy shop_status_read on public.beadoodle_shop_status for select to anon, authenticated using (true);

create or replace function public.beadoodle_can_preview_shop()
returns boolean language sql stable security invoker set search_path = '' as $$
  select coalesce((auth.jwt() -> 'app_metadata') @> '{"beadoodle_order_admin":true}'::jsonb, false);
$$;
revoke all on function public.beadoodle_can_preview_shop() from public, anon, authenticated;
grant execute on function public.beadoodle_can_preview_shop() to authenticated;

drop policy if exists shop_status_owner_update on public.beadoodle_shop_status;
create policy shop_status_owner_update on public.beadoodle_shop_status for update to authenticated
  using (public.beadoodle_can_preview_shop()) with check (public.beadoodle_can_preview_shop());

drop policy if exists shop_must_be_open_for_customer_insert on public.orders;
create policy shop_must_be_open_for_customer_insert on public.orders as restrictive for insert to anon, authenticated
  with check (
    coalesce((auth.jwt() -> 'app_metadata') @> '{"beadoodle_order_admin":true}'::jsonb, false)
    or exists (select 1 from public.beadoodle_shop_status where id = 1 and is_open)
  );
commit;
select is_open from public.beadoodle_shop_status where id = 1;
