# Connect Beadoodle to Supabase

This enables customer orders from any device to appear in the signed-in Seller Centre. Supabase is the shared database; the customer page never receives permission to read customer orders.

## 1. Create your Supabase project

1. Go to [supabase.com/dashboard](https://supabase.com/dashboard) and create an account/project.
2. Choose **New project**, name it **Beadoodle**, select a region close to you (Singapore is a good choice if offered), and create a strong database password. Save that password privately.
3. Wait for the project to finish provisioning.

## 2. Create the tables and access rules

1. Open **SQL Editor** in the Beadoodle project.
2. Open this repository's `supabase-schema.sql`, copy all its contents into a new SQL query, and choose **Run**.
3. In **Authentication settings**, turn off public sign-ups. Customers place guest orders and do not need accounts.
4. In **Authentication → Users**, add the one owner user you will use for the Seller Centre. Use your own email and a password you choose privately.

The SQL enables Row Level Security. Visitors can read active products and add pending orders only. The signed-in owner can read/update orders and manage products.

## 3. Add the public project settings

1. In the project dashboard, open **Connect** and copy the **Project URL** and **Publishable key**. The publishable key starts with `sb_publishable_`; older projects may show the legacy `anon` key.
2. Put those two values in `supabase-config.js` as `url` and `anonKey`.
3. Never put a `secret` or `service_role` key in this project. The browser key is public by design; the SQL access rules protect the data.

Once those settings are saved, the shop will load Active products from Supabase and send checkouts to its `orders` table. Sign in to `seller.html` with the owner account to see them. Keep the Seller Centre URL to yourself; the sign-in and database rules protect order data.

## Before inviting customers

- Replace the example designs and prices with your real catalog in the Seller Centre after connecting it.
- Configure the owner user and confirm that public sign-ups are off.
- This app records orders and payment status; it does not collect card details or process payments.

Official Supabase guidance: [API keys](https://supabase.com/docs/guides/getting-started/api-keys), [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security).
