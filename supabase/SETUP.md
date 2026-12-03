# Central Online Database Setup (Supabase)

This project is being migrated from browser-only storage to a central PostgreSQL database using Supabase.

## What this provides
- One shared database for all regions and users.
- Supabase Auth for individual employee login.
- PostgreSQL Row Level Security (RLS) for role-based access.
- Private bank-slip storage (JPG/PNG, maximum 8 MB).
- Role model: ADMIN, RSM, ASM, SO, DB.

## Required setup by the project owner
1. Create a Supabase project in the company-approved account.
2. Open **SQL Editor** and run `supabase/schema.sql` in full.
3. In **Authentication**, create employee accounts. The eventual app login will use employee IDs; do not store plaintext passwords in the database.
4. For each Auth user, create a matching `public.profiles` row with the Auth user's UUID, employee ID, employee name, role and assigned Region/Area/DB Code.
5. Add SO-to-distributor assignments in `public.profile_distributor_assignments`.
6. Provide the project URL and **publishable/anon key** for frontend configuration only. Never provide or commit the `service_role` key, database password, or any secret key.

## Role visibility enforced by the database
- ADMIN: national data.
- RSM: own Region.
- ASM: own Region + Area.
- SO: only assigned distributors.
- DB: own Distributor Code.

The browser UI's existing filters are not a security boundary. RLS is the authority for every database read/write.

## Important implementation status
The SQL schema and RLS baseline are committed. The existing `index.html` is still the browser-only prototype and has **not yet been connected** to Supabase. Do not enter live payment data until application integration and end-to-end permission tests are completed.

## Next implementation steps
1. Add Supabase client configuration without embedding any secret key.
2. Replace LocalStorage payment/master reads and writes with authenticated database operations.
3. Upload bank slips to the private Storage bucket and store the object path on the payment record.
4. Add Admin employee provisioning and assignment workflows.
5. Test all five roles with separate accounts, including cross-region/area access denial.
6. Add controlled migration/import of existing local master/payment data.

## Existing local data
The current prototype stores records, master data, audit logs and slip images in each browser separately. Those records do not automatically appear in Supabase. A reviewed import/backup process is required before cutover.
