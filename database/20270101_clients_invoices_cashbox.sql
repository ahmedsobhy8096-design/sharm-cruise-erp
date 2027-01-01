-- SHARM CRUISE ERP: customer, invoice, office-ledger and cash-handover modules
-- Applied to production project rqfkdagusitctapgjpuq on 2027-01-01.
begin;
create table if not exists public.clients (
 id uuid primary key default gen_random_uuid(),
 full_name text not null,
 phone text,
 email text,
 hotel_id uuid references public.hotels(id) on delete set null,
 notes text,
 is_active boolean not null default true,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table public.bookings add column if not exists client_id uuid references public.clients(id) on delete set null;
create index if not exists clients_phone_idx on public.clients(phone);
create index if not exists bookings_client_idx on public.bookings(client_id);
insert into public.clients(full_name,phone)
select distinct trim(b.client_name),nullif(trim(b.client_phone),'')
from public.bookings b
where nullif(trim(coalesce(b.client_name,'')),'') is not null
and not exists (select 1 from public.clients c where lower(c.full_name)=lower(trim(b.client_name)) and coalesce(c.phone,'')=coalesce(nullif(trim(b.client_phone),''),''));
update public.bookings b set client_id=c.id
from public.clients c
where b.client_id is null and nullif(trim(coalesce(b.client_name,'')),'') is not null
and lower(c.full_name)=lower(trim(b.client_name))
and coalesce(c.phone,'')=coalesce(nullif(trim(b.client_phone),''),'');
create or replace function public.current_staff_role() returns text
language sql stable security invoker set search_path=public
as $$ select role from public.user_profiles where user_id=auth.uid() and is_active=true limit 1 $$;
alter table public.clients enable row level security;
drop policy if exists "staff read clients" on public.clients;
create policy "staff read clients" on public.clients for select to authenticated using (public.current_staff_role() in ('manager','accounts','marketing','operations'));
drop policy if exists "manager accounts insert clients" on public.clients;
create policy "manager accounts insert clients" on public.clients for insert to authenticated with check (public.current_staff_role() in ('manager','accounts'));
drop policy if exists "manager accounts update clients" on public.clients;
create policy "manager accounts update clients" on public.clients for update to authenticated using (public.current_staff_role() in ('manager','accounts')) with check (public.current_staff_role() in ('manager','accounts'));
drop policy if exists "manager delete clients" on public.clients;
create policy "manager delete clients" on public.clients for delete to authenticated using (public.current_staff_role()='manager');
drop policy if exists "manager inserts invoices" on public.invoices;
drop policy if exists "finance roles can read invoices" on public.invoices;
drop policy if exists "manager updates invoices" on public.invoices;
drop policy if exists "finance read invoices" on public.invoices;
create policy "finance read invoices" on public.invoices for select to authenticated using (public.current_staff_role() in ('manager','accounts'));
drop policy if exists "finance insert invoices" on public.invoices;
create policy "finance insert invoices" on public.invoices for insert to authenticated with check (public.current_staff_role() in ('manager','accounts'));
drop policy if exists "finance update invoices" on public.invoices;
create policy "finance update invoices" on public.invoices for update to authenticated using (public.current_staff_role() in ('manager','accounts')) with check (public.current_staff_role() in ('manager','accounts'));
drop policy if exists "manager inserts invoice_items" on public.invoice_items;
drop policy if exists "finance roles can read invoice_items" on public.invoice_items;
drop policy if exists "finance read invoice_items" on public.invoice_items;
create policy "finance read invoice_items" on public.invoice_items for select to authenticated using (public.current_staff_role() in ('manager','accounts'));
drop policy if exists "finance insert invoice_items" on public.invoice_items;
create policy "finance insert invoice_items" on public.invoice_items for insert to authenticated with check (public.current_staff_role() in ('manager','accounts'));
drop policy if exists "manager inserts payments" on public.payments;
drop policy if exists "finance roles can read payments" on public.payments;
drop policy if exists "finance read payments" on public.payments;
create policy "finance read payments" on public.payments for select to authenticated using (public.current_staff_role() in ('manager','accounts'));
drop policy if exists "finance insert payments" on public.payments;
create policy "finance insert payments" on public.payments for insert to authenticated with check (public.current_staff_role() in ('manager','accounts'));
alter view public.invoice_balances set (security_invoker = true);
grant select on public.invoice_balances to authenticated;
drop policy if exists "manager inserts cash_handovers" on public.cash_handovers;
drop policy if exists "finance roles can read cash_handovers" on public.cash_handovers;
drop policy if exists "finance inserts cash_handovers" on public.cash_handovers;
create policy "finance inserts cash_handovers" on public.cash_handovers for insert to authenticated with check (public.current_staff_role() in ('manager','accounts'));
create policy "finance roles can read cash_handovers" on public.cash_handovers for select to authenticated using (public.current_staff_role() in ('manager','accounts'));
drop policy if exists "manager inserts cash_handover_lines" on public.cash_handover_lines;
drop policy if exists "finance roles can read cash_handover_lines" on public.cash_handover_lines;
drop policy if exists "finance inserts cash_handover_lines" on public.cash_handover_lines;
create policy "finance inserts cash_handover_lines" on public.cash_handover_lines for insert to authenticated with check (public.current_staff_role() in ('manager','accounts'));
create policy "finance roles can read cash_handover_lines" on public.cash_handover_lines for select to authenticated using (public.current_staff_role() in ('manager','accounts'));
commit;
