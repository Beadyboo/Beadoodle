-- Add the editable shipping fields to an existing Beadoodle order table.
alter table public.orders
  add column if not exists courier text not null default '',
  add column if not exists tracking_number text not null default '';
