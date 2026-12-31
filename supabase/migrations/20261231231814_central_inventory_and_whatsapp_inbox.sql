create table if not exists public.inventory_items (
 id uuid primary key default gen_random_uuid(),
 sku text not null unique,
 name text not null,
 unit text not null default 'قطعة',
 min_qty numeric(14,3) not null default 0 check (min_qty >= 0),
 is_active boolean not null default true,
 created_by uuid references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.inventory_movements (
 id uuid primary key default gen_random_uuid(),
 item_id uuid not null references public.inventory_items(id),
 movement_type text not null check (movement_type in ('receipt','issue','return','adjustment')),
 quantity numeric(14,3) not null check (quantity > 0),
 reference text, party text, notes text,
 created_by uuid references auth.users(id),
 created_at timestamptz not null default now()
);
create table if not exists public.whatsapp_intake_cases (
 id uuid primary key default gen_random_uuid(),
 status text not null default 'collecting' check (status in ('collecting','ready_for_review','needs_review','approved','linked','rejected')),
 trip_date date, office_name text, hotel_name text,
 pax integer check (pax is null or pax >= 0),
 adults integer not null default 0 check (adults >= 0),
 children integer not null default 0 check (children >= 0),
 infants integer not null default 0 check (infants >= 0),
 room text, client_phone text, pickup_time text,
 amount numeric(14,2) not null default 0,
 currency text not null default 'EGP' check (currency in ('EGP','USD','EUR','GBP','JOD')),
 collection_note text, trip_type text, raw_summary text,
 extraction_data jsonb not null default '{}'::jsonb,
 booking_id uuid references public.bookings(id),
 created_by uuid references auth.users(id),
 reviewed_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.whatsapp_messages (
 id uuid primary key default gen_random_uuid(),
 external_message_id text unique,
 sender_name text not null default '',
 source_group text, message_text text not null,
 message_kind text not null default 'fragment',
 sent_at timestamptz, received_at timestamptz not null default now(),
 reply_to_external_id text,
 intake_case_id uuid references public.whatsapp_intake_cases(id) on delete set null,
 metadata jsonb not null default '{}'::jsonb,
 created_by uuid references auth.users(id)
);
alter table public.inventory_items enable row level security;
alter table public.inventory_movements enable row level security;
alter table public.whatsapp_intake_cases enable row level security;
alter table public.whatsapp_messages enable row level security;
grant select,insert,update,delete on public.inventory_items,public.inventory_movements,public.whatsapp_intake_cases,public.whatsapp_messages to authenticated;
drop policy if exists "staff read inventory items" on public.inventory_items;
create policy "staff read inventory items" on public.inventory_items for select to authenticated using (true);
drop policy if exists "manager manage inventory items" on public.inventory_items;
create policy "manager manage inventory items" on public.inventory_items for all to authenticated using ((select auth.jwt()->'app_metadata'->>'role')='manager') with check ((select auth.jwt()->'app_metadata'->>'role')='manager');
drop policy if exists "staff read inventory movements" on public.inventory_movements;
create policy "staff read inventory movements" on public.inventory_movements for select to authenticated using (true);
drop policy if exists "manager manage inventory movements" on public.inventory_movements;
create policy "manager manage inventory movements" on public.inventory_movements for all to authenticated using ((select auth.jwt()->'app_metadata'->>'role')='manager') with check ((select auth.jwt()->'app_metadata'->>'role')='manager');
drop policy if exists "staff read whatsapp messages" on public.whatsapp_messages;
create policy "staff read whatsapp messages" on public.whatsapp_messages for select to authenticated using (true);
drop policy if exists "staff insert whatsapp messages" on public.whatsapp_messages;
create policy "staff insert whatsapp messages" on public.whatsapp_messages for insert to authenticated with check ((select auth.jwt()->'app_metadata'->>'role') in ('manager','operations'));
drop policy if exists "manager manage whatsapp messages" on public.whatsapp_messages;
create policy "manager manage whatsapp messages" on public.whatsapp_messages for all to authenticated using ((select auth.jwt()->'app_metadata'->>'role')='manager') with check ((select auth.jwt()->'app_metadata'->>'role')='manager');
drop policy if exists "staff read whatsapp cases" on public.whatsapp_intake_cases;
create policy "staff read whatsapp cases" on public.whatsapp_intake_cases for select to authenticated using (true);
drop policy if exists "staff insert whatsapp cases" on public.whatsapp_intake_cases;
create policy "staff insert whatsapp cases" on public.whatsapp_intake_cases for insert to authenticated with check ((select auth.jwt()->'app_metadata'->>'role') in ('manager','operations'));
drop policy if exists "manager manage whatsapp cases" on public.whatsapp_intake_cases;
create policy "manager manage whatsapp cases" on public.whatsapp_intake_cases for all to authenticated using ((select auth.jwt()->'app_metadata'->>'role')='manager') with check ((select auth.jwt()->'app_metadata'->>'role')='manager');
