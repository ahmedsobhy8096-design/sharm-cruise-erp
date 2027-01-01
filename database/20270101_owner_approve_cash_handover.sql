-- Owner-only approval for pending daily cash handovers.
create or replace function public.approve_cash_handover(p_handover_id uuid)
returns table(handover_no bigint, status text)
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
begin
  if public.current_staff_role() <> 'manager' then
    raise exception 'Only the main manager can approve cash handovers' using errcode = '42501';
  end if;
  return query
  update public.cash_handovers h
     set status = 'confirmed', received_by = auth.uid()
   where h.id = p_handover_id and h.status = 'pending'
  returning h.handover_no, h.status;
  if not found then
    raise exception 'Handover not found or no longer pending' using errcode = 'P0002';
  end if;
end;
$$;
revoke all on function public.approve_cash_handover(uuid) from public;
grant execute on function public.approve_cash_handover(uuid) to authenticated;
