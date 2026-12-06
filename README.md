# Beadoodle

- `index.html` is the customer shop.
- `seller.html` is the owner Seller Centre.
- `supabase-config.js` holds only the public project URL and publishable key.
- `backend.js` connects both pages to Supabase REST/Auth.
- `supabase-schema.sql` creates products/orders tables, recalculates customer order totals from active catalog prices, and enables row-level access policies.
- `SUPABASE_SETUP.md` gives the account and database setup steps.

Before Supabase is configured, checkout is a local preview only; it does not send customer orders to Beadoodle. Products and prices in the storefront are examples. The app records orders and payment status but does not process card payments.
