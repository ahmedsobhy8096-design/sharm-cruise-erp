create or replace function public.guard_vehicle_dispatch_changes()
returns trigger
language plpgsql
security definer
set search_path=public
as $$
declare
 v_max_assigned integer:=0;
begin
 if new.capacity is distinct from old.capacity then
  if exists(select 1 from public.dispatch_route_plans p where p.vehicle_id=old.id and p.status='suggested') then
   raise exception 'للسيارة مقترح توزيع معلق؛ ألغِ المقترح قبل تغيير السعة';
  end if;
  select coalesce(max(x.pax),0) into v_max_assigned
  from (
   select coalesce(sum(t.passenger_count),0)::integer as pax
   from public.transfers t
   where t.vehicle_id=old.id and t.status in('assigned','picked_up') and t.direction in('outbound','round_trip')
   group by t.trip_id
  ) x;
  if new.capacity is null or new.capacity<1 or new.capacity<v_max_assigned then
   raise exception 'السعة الجديدة أقل من أكبر عدد ركاب مسند حاليًا (%).',v_max_assigned;
  end if;
 end if;
 if old.is_active and not new.is_active then
  if exists(select 1 from public.dispatch_route_plans p where p.vehicle_id=old.id and p.status='suggested') then
   raise exception 'للسيارة مقترح توزيع معلق؛ ألغِ المقترح قبل إيقافها';
  end if;
  if exists(select 1 from public.transfers t where t.vehicle_id=old.id and t.status in('assigned','picked_up')) then
   raise exception 'لا يمكن إيقاف السيارة ولديها تكليفات بدأت أو تم إسنادها';
  end if;
 end if;
 return new;
end;
$$;
drop trigger if exists guard_vehicle_dispatch_changes on public.vehicles;
create trigger guard_vehicle_dispatch_changes
before update of capacity,is_active on public.vehicles
for each row execute function public.guard_vehicle_dispatch_changes();
