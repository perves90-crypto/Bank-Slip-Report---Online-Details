# Distributor Bank Payment Management System

A responsive web application for national distributor bank-payment entry, bank-slip storage, role-scoped reporting and Excel exports.

## Selected production architecture
- Central online PostgreSQL database through Supabase.
- Supabase Auth for individual employee accounts.
- PostgreSQL Row Level Security (RLS) enforcing ADMIN / RSM / ASM / SO / DB visibility.
- Private Supabase Storage bucket for JPG/PNG bank slips.
- Role scopes: ADMIN = national; RSM = own Region; ASM = own Area; SO = assigned DB Points; DB = own distributor.

## Current implementation status
- Supabase project URL and publishable key are configured in `supabase-config.js`.
- The Supabase JS client is loaded by `index.html`.
- The browser prototype's payment, master and slip data operations still use local browser storage; they are not yet synchronized to Supabase.
- Initial Supabase PostgreSQL schema, role policies and private bank-slip bucket setup are in `supabase/schema.sql`.
- Setup instructions and migration status are in `supabase/SETUP.md`.
- The Supabase client is initialized, but employee authentication and live payment/master/slip CRUD are **not yet integrated**. The SQL schema is a starting migration and requires execution plus role-by-role security testing before production use.

## Setup
1. Create a Supabase project owned by the company.
2. Run `supabase/schema.sql` in Supabase SQL Editor.
3. Follow `supabase/SETUP.md` to create Auth users and profile assignments.
4. Complete the frontend integration and permission tests before entering real payment data.

Never commit Supabase service-role keys, database passwords, private keys, or other secrets. Only a publishable/anon key may be used in browser configuration, protected by correctly configured RLS.
