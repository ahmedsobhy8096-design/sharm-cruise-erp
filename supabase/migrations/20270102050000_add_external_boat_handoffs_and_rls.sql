alter table public.external_boat_companies enable row level security;
drop policy if exists external_boat_companies_staff_read on public.external_boat_companies;
create policy external_boat_companies_staff_read
on public.external_boat_companies for select to authenticated
using (public.current_staff_role() in ('manager','operations','accounts','marketing'));
drop policy if exists external_boat_companies_manager_write on public.external_boat_companies;
create policy external_boat_companies_manager_write
on public.external_boat_companies for all to authenticated
using (public.current_staff_role() = 'manager')
with check (public.current_staff_role() = 'manager');

create table if not exists public.external_boat_handoffs (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.external_boat_companies(id),
 intake_case_id uuid references public.whatsapp_intake_cases(id),
 booking_id uuid references public.bookings(id),
 passenger_count integer not null check (passenger_count > 0),
 status text not null default 'pending' check (status in ('pending','approved','rejected','cancelled')),
 notes text,
 created_by uuid references auth.users(id),
 approved_by uuid references auth.users(id),
 approved_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint external_boat_handoffs_one_source check (
   (intake_case_id is not null and booking_id is null) or
   (intake_case_id is null and booking_id is not null)
 )
);
create unique index if not exists external_boat_handoffs_active_intake_unique
on public.external_boat_handoffs(intake_case_id)
where intake_case_id is not null and status in ('pending','approved');
create unique index if not exists external_boat_handoffs_active_booking_unique
on public.external_boat_handoffs(booking_id)
where booking_id is not null and status in ('pending','approved');
create index if not exists external_boat_handoffs_status_created_idx
on public.external_boat_handoffs(status,created_at desc);

alter table public.external_boat_handoffs enable row level security;
drop policy if exists external_boat_handoffs_staff_read on public.external_boat_handoffs;
create policy external_boat_handoffs_staff_read
on public.external_boat_handoffs for select to authenticated
using (public.current_staff_role() in ('manager','operations'));
drop policy if exists external_boat_handoffs_ops_insert on public.external_boat_handoffs;
create policy external_boat_handoffs_ops_insert
on public.external_boat_handoffs for insert to authenticated
with check (public.current_staff_role() in ('manager','operations') and created_by=auth.uid());
drop policy if exists external_boat_handoffs_manager_update on public.external_boat_handoffs;
create policy external_boat_handoffs_manager_update
on public.external_boat_handoffs for update to authenticated
using (public.current_staff_role()='manager')
with check (public.current_staff_role()='manager');

create or replace function public.approve_external_boat_handoff(p_handoff_id uuid)
returns uuid
language plpgsql
security definer
set search_path=public,auth
as $$
declare v_h public.external_boat_handoffs%rowtype;
begin
 if auth.uid() is null or public.current_staff_role() is distinct from 'manager' then
   raise exception 'اعتماد التسليم الخارجي متاح للمدير الرئيسي فقط' using errcode='42501';
 end if;
 select * into v_h from public.external_boat_handoffs where id=p_handoff_id for update;
 if not found then raise exception 'طلب التسليم الخارجي غير موجود'; end if;
 if v_h.status<>'pending' then raise exception 'طلب التسليم ليس في حالة انتظار'; end if;
 if not exists(select 1 from public.external_boat_companies where id=v_h.company_id and is_active=true) then
   raise exception 'الشركة الخارجية غير نشطة';
 end if;
 update public.external_boat_handoffs
 set status='approved',approved_by=auth.uid(),approved_at=now(),updated_at=now()
 where id=p_handoff_id;
 return p_handoff_id;
end;
$$;
