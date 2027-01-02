begin;
drop policy if exists "accounts update within five days pending handover lines" on public.cash_handover_lines;
drop policy if exists "manager updates cash_handover_lines" on public.cash_handover_lines;
create policy "finance update cash handover lines" on public.cash_handover_lines
for update to authenticated
using (
  (select public.current_staff_role())='manager'
  or ((select public.current_staff_role())='accounts' and exists (
    select 1 from public.cash_handovers h
    where h.id=cash_handover_lines.handover_id
      and h.created_at >= now()-interval '5 days' and h.status='pending'
  ))
)
with check (
  (select public.current_staff_role())='manager'
  or ((select public.current_staff_role())='accounts' and exists (
    select 1 from public.cash_handovers h
    where h.id=cash_handover_lines.handover_id
      and h.created_at >= now()-interval '5 days' and h.status='pending'
  ))
);
drop policy if exists "accounts update within five days pending handovers" on public.cash_handovers;
drop policy if exists "manager updates cash_handovers" on public.cash_handovers;
create policy "finance update cash handovers" on public.cash_handovers
for update to authenticated
using (
  (select public.current_staff_role())='manager'
  or ((select public.current_staff_role())='accounts' and created_at >= now()-interval '5 days' and status='pending')
)
with check (
  (select public.current_staff_role())='manager'
  or ((select public.current_staff_role())='accounts' and created_at >= now()-interval '5 days' and status='pending')
);
drop policy if exists "accounts update within five days invoices" on public.invoices;
drop policy if exists "manager updates invoices" on public.invoices;
create policy "finance update invoices" on public.invoices
for update to authenticated
using (
  (select public.current_staff_role())='manager'
  or ((select public.current_staff_role())='accounts' and created_at >= now()-interval '5 days')
)
with check (
  (select public.current_staff_role())='manager'
  or ((select public.current_staff_role())='accounts' and created_at >= now()-interval '5 days')
);
drop policy if exists "accounts update within five days payments" on public.payments;
drop policy if exists "manager updates payments" on public.payments;
create policy "finance update payments" on public.payments
for update to authenticated
using (
  (select public.current_staff_role())='manager'
  or ((select public.current_staff_role())='accounts' and received_at >= now()-interval '5 days')
)
with check (
  (select public.current_staff_role())='manager'
  or ((select public.current_staff_role())='accounts' and received_at >= now()-interval '5 days')
);
commit;