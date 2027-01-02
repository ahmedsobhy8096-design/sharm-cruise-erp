create or replace function public.cancel_planned_transfers_with_route_plan()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
begin
  if new.status = 'cancelled' and old.status is distinct from new.status then
    update public.transfers
       set status = 'cancelled',
           notes = concat_ws(E'\n', nullif(notes, ''), 'Cancelled automatically because the route suggestion was superseded or cancelled')
     where route_plan_id = old.id
       and status = 'planned';
  end if;
  return new;
end;
$function$;

drop trigger if exists dispatch_plan_cancel_planned_transfers on public.dispatch_route_plans;
create trigger dispatch_plan_cancel_planned_transfers
after update of status on public.dispatch_route_plans
for each row
when (new.status = 'cancelled' and old.status is distinct from new.status)
execute function public.cancel_planned_transfers_with_route_plan();
