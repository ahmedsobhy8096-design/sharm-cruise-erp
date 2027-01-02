create or replace function public.enforce_trip_boat_capacity()
returns trigger
language plpgsql
set search_path to 'public','pg_temp'
as $function$
declare
  v_licensed_capacity integer;
  v_already_booked integer;
  v_incoming_pax integer;
begin
  if new.status='cancelled' then return new; end if;
  perform pg_advisory_xact_lock(hashtextextended(new.trip_id::text,20270101));
  select b.licensed_capacity into v_licensed_capacity
  from public.trips t join public.boats b on b.id=t.boat_id
  where t.id=new.trip_id for update of t;
  if v_licensed_capacity is null or v_licensed_capacity<=0 then
    raise exception 'لا توجد سعة مرخصة صحيحة للمركب المرتبط بالرحلة.';
  end if;
  select coalesce(sum(b.adults+b.children+b.infants+coalesce(b.complimentary_count,0)),0)::integer
  into v_already_booked
  from public.bookings b
  where b.trip_id=new.trip_id and b.status<>'cancelled' and b.id is distinct from new.id;
  v_incoming_pax:=coalesce(new.adults,0)+coalesce(new.children,0)+coalesce(new.infants,0)+coalesce(new.complimentary_count,0);
  if v_already_booked+v_incoming_pax>v_licensed_capacity then
    raise exception 'تجاوز سعة المركب المرخصة. السعة: %، المحجوز: %، الحجز الجديد: %.',
      v_licensed_capacity,v_already_booked,v_incoming_pax using errcode='23514';
  end if;
  return new;
end;
$function$;
