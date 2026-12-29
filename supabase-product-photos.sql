-- Beadoodle listing photos: a unique JPEG path per product and a dedicated public bucket.
-- Store only photos intended to be visible to customers. Existing products remain unchanged.
alter table public.products add column if not exists image_path text;
alter table public.products add constraint products_image_path_valid check (
  image_path is null or image_path ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.]jpg$'
);
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('beadoodle-product-photos','beadoodle-product-photos',true,5242880,array['image/jpeg'])
on conflict (id) do nothing;
create policy "Beadoodle owner can upload product photos" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'beadoodle-product-photos'
  and name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.]jpg$'
  and coalesce(((select auth.jwt()) -> 'app_metadata') @> '{"beadoodle_order_admin":true}'::jsonb, false)
);
notify pgrst, 'reload schema';
