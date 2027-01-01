-- SHARM CRUISE: persist booking language and keep booking + transfer + initial collection atomic.
-- Applied to Supabase project rqfkdagusitctapgjpuq on 2027-01-01.
begin;
alter table public.bookings
  add column if not exists customer_language text not null default 'en'
  check (customer_language in ('ar','en','ru','it'));
create or replace function public.create_booking_atomic(p jsonb)
returns text
language plpgsql
set search_path to 'public','pg_temp'
as $function$
declare
  v_trip uuid;
  b public.bookings;
  v_id uuid;
  v_no text;
begin
  if auth.uid() is null then
    raise exception 'يلزم تسجيل الدخول' using errcode='42501';
  end if;
  if public.current_staff_role() <> 'manager' then
    raise exception 'تسجيل الحجوزات يحتاج اعتماد المدير' using errcode='42501';
  end if;
  if coalesce((p->>'adults')::integer,0)
     + coalesce((p->>'children')::integer,0)
     + coalesce((p->>'infants')::integer,0) <= 0 then
    raise exception 'أدخل عدد الركاب';
  end if;
  if coalesce(p->>'customer_language','en') not in ('ar','en','ru','it') then
    raise exception 'لغة العميل غير مدعومة';
  end if;
  perform pg_advisory_xact_lock(hashtextextended((p->>'trip_date')||(p->>'boat_id'),0));
  select id into v_trip
    from trips
   where trip_date=(p->>'trip_date')::date
     and boat_id=(p->>'boat_id')::uuid
   limit 1;
  if v_trip is null then
    insert into trips(trip_date,boat_id,trip_type,status,pier_fee)
    values((p->>'trip_date')::date,(p->>'boat_id')::uuid,'regular','scheduled',5000)
    returning id into v_trip;
  end if;
  b := jsonb_populate_record(null::bookings,p);
  insert into bookings(
    trip_id,office_id,hotel_id,client_id,client_name,client_phone,
    adults,children,infants,pickup_time,currency,unit_price,status,customer_language
  )
  values(
    v_trip,b.office_id,b.hotel_id,b.client_id,b.client_name,b.client_phone,
    b.adults,b.children,b.infants,b.pickup_time,b.currency,b.unit_price,
    'confirmed',coalesce(p->>'customer_language','en')
  )
  returning id,booking_no::text into v_id,v_no;
  insert into transfers(
    trip_id,booking_id,pickup_hotel_id,pickup_time,passenger_count,direction,status,notes
  )
  values(
    v_trip,v_id,b.hotel_id,b.pickup_time,b.adults+b.children+b.infants,
    'round_trip','planned','Auto-created from booking SC-'||v_no
  );
  if coalesce((p->>'pay_amount')::numeric,0)>0 then
    insert into payments(office_id,booking_id,amount,currency,received_by,notes)
    values(
      b.office_id,v_id,(p->>'pay_amount')::numeric,p->>'pay_currency',
      auth.uid(),'تحصيل مرتبط بالحجز SC-'||v_no
    );
  end if;
  return v_no;
end;
$function$;
commit;
