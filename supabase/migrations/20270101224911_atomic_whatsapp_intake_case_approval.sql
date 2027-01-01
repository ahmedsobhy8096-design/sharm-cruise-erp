-- Approve a WhatsApp intake case and create its booking, transfer and optional collection atomically.
create or replace function public.approve_whatsapp_intake_case_atomic(
  p_case_id uuid,
  p_boat_id uuid
) returns text
language plpgsql
set search_path = public, pg_temp
as $function$
declare
  v_case public.whatsapp_intake_cases%rowtype;
  v_office_id uuid;
  v_hotel_id uuid;
  v_trip_id uuid;
  v_existing_trip_type text;
  v_booking_no text;
  v_trip_type text;
begin
  if auth.uid() is null or public.current_staff_role() is distinct from 'manager' then
    raise exception 'اعتماد حالة WhatsApp متاح للمدير الرئيسي فقط'
      using errcode = '42501';
  end if;

  select * into v_case
    from public.whatsapp_intake_cases
   where id = p_case_id
   for update;

  if not found then raise exception 'حالة WhatsApp غير موجودة'; end if;
  if v_case.status = 'linked' or v_case.booking_id is not null then
    raise exception 'تم ربط الحالة بحجز بالفعل';
  end if;
  if v_case.status = 'rejected' then
    raise exception 'لا يمكن اعتماد حالة مرفوضة';
  end if;
  if v_case.trip_date is null
     or coalesce(trim(v_case.office_name),'') = ''
     or coalesce(trim(v_case.hotel_name),'') = ''
     or v_case.pax is null or v_case.pax < 1 then
    raise exception 'أكمل التاريخ والمكتب والفندق وعدد الركاب قبل الاعتماد';
  end if;
  if v_case.adults + v_case.children + v_case.infants <> v_case.pax then
    raise exception 'تقسيم Adult + Child + Infant يجب أن يساوي إجمالي BX';
  end if;
  if v_case.amount < 0 or v_case.currency not in ('EGP','EUR','USD','GBP','JOD') then
    raise exception 'قيمة التحصيل أو العملة غير صحيحة';
  end if;
  if not exists(select 1 from public.boats where id=p_boat_id and is_active=true) then
    raise exception 'المركب غير موجود أو غير مفعل';
  end if;

  insert into public.offices(name)
  values(trim(v_case.office_name))
  on conflict (name) do update set name=excluded.name
  returning id into v_office_id;

  select id into v_hotel_id
    from public.hotels
   where lower(trim(name)) = lower(trim(v_case.hotel_name))
   order by is_active desc, name
   limit 1;
  if v_hotel_id is null then
    insert into public.hotels(name,is_active)
    values(trim(v_case.hotel_name),true)
    returning id into v_hotel_id;
  end if;

  v_trip_type := case when v_case.trip_type = 'private_trip' then 'private' else 'regular' end;
  perform pg_advisory_xact_lock(hashtextextended(v_case.trip_date::text || p_boat_id::text,0));
  select id,trip_type into v_trip_id,v_existing_trip_type
    from public.trips
   where trip_date=v_case.trip_date and boat_id=p_boat_id
   order by created_at
   limit 1
   for update;
  if v_trip_id is not null and v_existing_trip_type is distinct from v_trip_type then
    raise exception 'يوجد تشغيل لنفس المركب والتاريخ بنوع رحلة مختلف؛ راجع التشغيل قبل الاعتماد';
  end if;
  if v_trip_id is null then
    insert into public.trips(trip_date,boat_id,trip_type,status,pier_fee)
    values(v_case.trip_date,p_boat_id,v_trip_type,'scheduled',5000)
    returning id into v_trip_id;
  end if;

  v_booking_no := public.create_booking_atomic(jsonb_build_object(
    'trip_date',v_case.trip_date,
    'boat_id',p_boat_id,
    'office_id',v_office_id,
    'hotel_id',v_hotel_id,
    'client_name',null,
    'client_phone',nullif(trim(coalesce(v_case.client_phone,'')),''),
    'adults',v_case.adults,
    'children',v_case.children,
    'infants',v_case.infants,
    'pickup_time',nullif(trim(coalesce(v_case.pickup_time,'')),'')::time,
    'currency',v_case.currency,
    'unit_price',0,
    'pay_amount',v_case.amount,
    'pay_currency',case when v_case.amount > 0 then v_case.currency else null end,
    'customer_language','en',
    'notes','Created from approved WhatsApp intake ' || p_case_id
  ));

  update public.whatsapp_intake_cases
     set status='linked',
         booking_id=(select id from public.bookings where booking_no::text=v_booking_no),
         reviewed_at=now()
   where id=p_case_id;

  return v_booking_no;
end;
$function$;

revoke all on function public.approve_whatsapp_intake_case_atomic(uuid,uuid) from public;
revoke all on function public.approve_whatsapp_intake_case_atomic(uuid,uuid) from anon;
grant execute on function public.approve_whatsapp_intake_case_atomic(uuid,uuid) to authenticated;
