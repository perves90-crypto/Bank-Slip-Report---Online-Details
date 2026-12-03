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


## Bulk Employee Excel Import (two modes)

The Admin Console includes Employee Excel Import with two modes:

- Changes only: only rows in the uploaded file are created, updated, or deactivated. Employees not listed are untouched.
- Full Employee Master: rows are matched by Employee ID; new employees are invited, existing profiles are updated, and active non-ADMIN profiles missing from the file are set inactive. Existing payments and audit history remain unchanged.

### Excel columns

Required: Employee ID (or ID), Name, Role. For a new active employee, Email is also required because Supabase sends an account invitation to that address.

Optional: Region, Area, DB Point, DB Name, DB Code, Mobile, Status. Status accepts Active or Inactive; if omitted it defaults to Active. Allowed imported roles are RSM, ASM, SO, DB. ADMIN accounts are not created or deactivated by employee imports. PASS / Password columns are deliberately ignored; never place passwords in the file.

### Deploy the secure importer

1. Install and sign in to Supabase CLI on a trusted computer.
2. Link the project: `supabase link --project-ref bgdynpjfozkcdxdllela`.
3. Deploy: `supabase functions deploy admin-import-employees`.
4. Keep SUPABASE_SERVICE_ROLE_KEY only in Supabase Edge Function secrets. Never put it in GitHub, HTML, or browser JavaScript.
5. In Supabase Authentication → URL Configuration, set the Site URL and allowed redirect URL to the deployed GitHub Pages address so invitation links return to the application.

The browser import performs a Preview before submission. The Edge Function independently verifies the caller's active ADMIN profile; the browser cannot create accounts using the service-role key.
