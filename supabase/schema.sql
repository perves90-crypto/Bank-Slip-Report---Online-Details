-- National Distributor Bank Payment Reporting System
-- Supabase / PostgreSQL schema. Run in Supabase SQL Editor.
-- Roles are enforced by RLS; never expose the service_role key in the browser.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  employee_id text not null unique,
  employee_name text not null,
  role text not null check (role in ('ADMIN','RSM','ASM','SO','DB')),
  region text,
  area text,
  db_point text,
  db_name text,
  db_code text,
  mobile_number text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.distributors (
  id uuid primary key default gen_random_uuid(),
  distributor_code text,
  dealer_name text not null,
  region text not null,
  area text not null,
  zone text,
  db_point text,
  mobile_number text,
  status text not null default 'Active' check (status in ('Active','Inactive','Pending')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists distributors_code_unique
  on public.distributors (distributor_code)
  where distributor_code is not null and distributor_code <> '';

create table if not exists public.profile_distributor_assignments (
  profile_user_id uuid not null references public.profiles(user_id) on delete cascade,
  distributor_id uuid not null references public.distributors(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (profile_user_id, distributor_id)
);

create table if not exists public.db_applications (
  id uuid primary key default gen_random_uuid(),
  dealer_name text not null,
  region text not null,
  area text not null,
  zone text,
  db_point text,
  mobile_number text,
  proposed_distributor_code text,
  status text not null default 'Pending' check (status in ('Pending','Approved','Rejected')),
  requested_by uuid not null references auth.users(id),
  reviewed_by uuid references auth.users(id),
  review_reason text,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);

create table if not exists public.payment_records (
  id uuid primary key default gen_random_uuid(),
  payment_date date not null,
  distributor_id uuid references public.distributors(id),
  distributor_code text,
  region text not null,
  area text not null,
  zone text,
  db_point text,
  dealer_name text not null,
  bank_amount bigint not null check (bank_amount > 0),
  bank_name text not null check (bank_name in ('PBL H&S','PBL TK FOOD','DBBL TK FOOD','IBBL H&S','IBBL TK FOOD')),
  branch_name text not null,
  payment_mode text not null default 'Online' check (payment_mode = 'Online'),
  slip_path text,
  submitted_by uuid not null references auth.users(id),
  submitted_employee_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  is_deleted boolean not null default false,
  deleted_at timestamptz,
  delete_reason text
);
create index if not exists payment_records_date_idx on public.payment_records(payment_date desc);
create index if not exists payment_records_distributor_idx on public.payment_records(distributor_id);
create index if not exists payment_records_region_area_idx on public.payment_records(region, area);

create table if not exists public.payment_audit_logs (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payment_records(id),
  action text not null,
  reason text not null,
  actor_user_id uuid not null references auth.users(id),
  before_data jsonb,
  after_data jsonb,
  created_at timestamptz not null default now()
);

create or replace function public.current_user_role()
returns text language sql stable security definer set search_path = public
as $$
  select role from public.profiles
  where user_id = auth.uid() and is_active = true
  limit 1;
$$;

create or replace function public.current_user_region()
returns text language sql stable security definer set search_path = public
as $$
  select region from public.profiles where user_id = auth.uid() and is_active = true limit 1;
$$;

create or replace function public.current_user_area()
returns text language sql stable security definer set search_path = public
as $$
  select area from public.profiles where user_id = auth.uid() and is_active = true limit 1;
$$;

create or replace function public.can_access_distributor(target_distributor uuid)
returns boolean language sql stable security definer set search_path = public
as $$
  select exists (
    select 1
    from public.distributors d
    join public.profiles p on p.user_id = auth.uid() and p.is_active = true
    where d.id = target_distributor
      and (
        p.role = 'ADMIN'
        or (p.role = 'RSM' and lower(coalesce(d.region,'')) = lower(coalesce(p.region,'')))
        or (p.role = 'ASM' and lower(coalesce(d.region,'')) = lower(coalesce(p.region,'')) and lower(coalesce(d.area,'')) = lower(coalesce(p.area,'')))
        or (p.role = 'DB' and lower(coalesce(d.distributor_code,'')) = lower(coalesce(p.db_code,'')))
        or (p.role = 'SO' and exists (
          select 1 from public.profile_distributor_assignments a
          where a.profile_user_id = p.user_id and a.distributor_id = d.id
        ))
      )
  );
$$;

create or replace function public.can_access_region(target_region text, target_area text default null)
returns boolean language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.user_id = auth.uid() and p.is_active = true
      and (
        p.role = 'ADMIN'
        or (p.role = 'RSM' and lower(coalesce(p.region,'')) = lower(coalesce(target_region,'')))
        or (p.role = 'ASM' and lower(coalesce(p.region,'')) = lower(coalesce(target_region,'')) and lower(coalesce(p.area,'')) = lower(coalesce(target_area,'')))
      )
  );
$$;

alter table public.profiles enable row level security;
alter table public.distributors enable row level security;
alter table public.profile_distributor_assignments enable row level security;
alter table public.db_applications enable row level security;
alter table public.payment_records enable row level security;
alter table public.payment_audit_logs enable row level security;

drop policy if exists "profiles read scoped" on public.profiles;
create policy "profiles read scoped" on public.profiles for select to authenticated
using (
  user_id = auth.uid()
  or public.current_user_role() = 'ADMIN'
  or (role in ('ASM','SO','DB') and public.can_access_region(region, area))
  or (public.current_user_role() = 'RSM' and lower(coalesce(region,'')) = lower(coalesce(public.current_user_region(),'')))
);

drop policy if exists "admin manages profiles" on public.profiles;
create policy "admin manages profiles" on public.profiles for all to authenticated
using (public.current_user_role() = 'ADMIN')
with check (public.current_user_role() = 'ADMIN');

drop policy if exists "distributors scoped read" on public.distributors;
create policy "distributors scoped read" on public.distributors for select to authenticated
using (public.can_access_region(region, area) or public.can_access_distributor(id));

drop policy if exists "admin manages distributors" on public.distributors;
create policy "admin manages distributors" on public.distributors for all to authenticated
using (public.current_user_role() = 'ADMIN')
with check (public.current_user_role() = 'ADMIN');

drop policy if exists "RSM ASM manage distributors" on public.distributors;
create policy "RSM ASM manage distributors" on public.distributors for update to authenticated
using (public.can_access_distributor(id) and public.current_user_role() in ('RSM','ASM'))
with check (public.can_access_distributor(id) and public.current_user_role() in ('RSM','ASM'));

drop policy if exists "assignments scoped read" on public.profile_distributor_assignments;
create policy "assignments scoped read" on public.profile_distributor_assignments for select to authenticated
using (profile_user_id = auth.uid() or public.current_user_role() = 'ADMIN'
  or exists (select 1 from public.profiles target where target.user_id=profile_user_id and public.can_access_region(target.region,target.area)));

drop policy if exists "admin manages assignments" on public.profile_distributor_assignments;
create policy "admin manages assignments" on public.profile_distributor_assignments for all to authenticated
using (public.current_user_role() = 'ADMIN')
with check (public.current_user_role() = 'ADMIN');

drop policy if exists "db applications scoped read" on public.db_applications;
create policy "db applications scoped read" on public.db_applications for select to authenticated
using (public.current_user_role()='ADMIN' or requested_by=auth.uid() or public.can_access_region(region,area));

drop policy if exists "ASM RSM submit DB applications" on public.db_applications;
create policy "ASM RSM submit DB applications" on public.db_applications for insert to authenticated
with check (public.current_user_role() in ('ASM','RSM') and requested_by=auth.uid() and public.can_access_region(region,area));

drop policy if exists "RSM ADMIN review DB applications" on public.db_applications;
create policy "RSM ADMIN review DB applications" on public.db_applications for update to authenticated
using (public.current_user_role()='ADMIN' or (public.current_user_role()='RSM' and lower(coalesce(region,''))=lower(coalesce(public.current_user_region(),''))))
with check (public.current_user_role()='ADMIN' or (public.current_user_role()='RSM' and lower(coalesce(region,''))=lower(coalesce((select p.region from public.profiles p where p.user_id=auth.uid()),''))));

drop policy if exists "payments scoped read" on public.payment_records;
create policy "payments scoped read" on public.payment_records for select to authenticated
using (
  public.current_user_role()='ADMIN'
  or (distributor_id is not null and public.can_access_distributor(distributor_id))
  or (distributor_id is null and public.can_access_region(region,area))
);

drop policy if exists "payments scoped insert" on public.payment_records;
create policy "payments scoped insert" on public.payment_records for insert to authenticated
with check (
  submitted_by=auth.uid()
  and (
    (distributor_id is not null and public.can_access_distributor(distributor_id))
    or (distributor_id is null and public.current_user_role() in ('RSM','ASM','SO') and public.can_access_region(region,area))
  )
);

drop policy if exists "payments scoped update" on public.payment_records;
create policy "payments scoped update" on public.payment_records for update to authenticated
using (
  public.current_user_role()='ADMIN'
  or (distributor_id is not null and public.can_access_distributor(distributor_id))
)
with check (
  public.current_user_role()='ADMIN'
  or (distributor_id is not null and public.can_access_distributor(distributor_id))
);

drop policy if exists "audit scoped read" on public.payment_audit_logs;
create policy "audit scoped read" on public.payment_audit_logs for select to authenticated
using (
  public.current_user_role()='ADMIN'
  or exists (select 1 from public.payment_records r where r.id=payment_id
    and ((r.distributor_id is not null and public.can_access_distributor(r.distributor_id))
      or (r.distributor_id is null and public.can_access_region(r.region,r.area))))
);

drop policy if exists "audit insert own" on public.payment_audit_logs;
create policy "audit insert own" on public.payment_audit_logs for insert to authenticated
with check (actor_user_id=auth.uid());

-- Private bank-slip bucket. Upload/download must be authenticated and payment-scoped.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('bank-slips', 'bank-slips', false, 8388608, array['image/jpeg','image/png'])
on conflict (id) do update set public=false, file_size_limit=8388608, allowed_mime_types=array['image/jpeg','image/png'];

drop policy if exists "bank slips read scoped" on storage.objects;
create policy "bank slips read scoped" on storage.objects for select to authenticated
using (
  bucket_id='bank-slips'
  and exists (
    select 1 from public.payment_records r
    where r.slip_path = name
      and (public.current_user_role()='ADMIN'
        or (r.distributor_id is not null and public.can_access_distributor(r.distributor_id))
        or (r.distributor_id is null and public.can_access_region(r.region,r.area)))
  )
);

drop policy if exists "bank slips upload scoped" on storage.objects;
create policy "bank slips upload scoped" on storage.objects for insert to authenticated
with check (
  bucket_id='bank-slips'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "bank slips delete scoped" on storage.objects;
create policy "bank slips delete scoped" on storage.objects for delete to authenticated
using (bucket_id='bank-slips' and (storage.foldername(name))[1] = auth.uid()::text);

-- Safe upgrade for existing projects.
alter table public.profiles add column if not exists db_name text;


-- Isolated demo employee master. These rows never create Auth users or affect real profiles/payments.
create table if not exists public.demo_employees (
  employee_id text primary key,
  employee_name text not null,
  role text not null check (role in ('RSM','ASM','SO','DB')),
  region text,
  area text,
  db_point text,
  db_name text,
  db_code text,
  mobile_number text,
  status text not null default 'ACTIVE' check (status in ('ACTIVE','INACTIVE')),
  is_demo boolean not null default true check (is_demo = true),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.demo_employees enable row level security;
drop policy if exists "admin manages demo employees" on public.demo_employees;
create policy "admin manages demo employees" on public.demo_employees
for all to authenticated
using (public.current_user_role() = 'ADMIN')
with check (public.current_user_role() = 'ADMIN');
