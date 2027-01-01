-- Financial invoice edits are owner-only; accounts can still create consolidated invoices through the validated RPC.
drop policy if exists "finance update invoices" on public.invoices;
create policy "manager updates invoices"
on public.invoices
for update
to authenticated
using (public.current_staff_role() = 'manager')
with check (public.current_staff_role() = 'manager');
