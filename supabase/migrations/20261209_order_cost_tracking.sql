alter table public.orders add column if not exists item_cost numeric(10,2) not null default 0 check (item_cost >= 0);
alter table public.orders add column if not exists item_cost_entered boolean not null default false;
