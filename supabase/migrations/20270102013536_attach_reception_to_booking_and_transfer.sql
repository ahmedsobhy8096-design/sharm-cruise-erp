alter table public.transfers add column if not exists reception_id uuid references public.hotel_receptions(id) on delete restrict;
create index if not exists transfers_reception_idx on public.transfers(reception_id) where reception_id is not null;
create or replace function public.create_booking_atomic(p jsonb)
returns text
language plpgsql
set search_path to 'public','pg_temp'
as $function$
declare
  v_trip uuid;
  v_capacity integer;
  v_total_pax integer;
  b public.bookings;
  v_id uuid;
  v_no text;
  v_pay_amount numeric := coalesce((p->>'pay_amount')::numeric,0);
  v_pay_currency text := p->>'pay_currency';
  v_reception uuid := nullif(p->>'reception_id','')::uuid;
begin
  if auth.uid() is null then raise exception 'يلزم تسجيل الدخول' using errcode='42501'; end if;
  if public.current_staff_role() is distinct from 'manager' then raise exception 'تسجيل الحجوزات يحتاج اعتماد المدير' using errcode='42501'; end if;
  if p->>'trip_date' is null or p->>'boat_id' is null then raise exception 'تاريخ الرحلة والمركب مطلوبان'; end if;
  v_total_pax := coalesce((p->>'adults')::integer,0)+coalesce((p->>'children')::integer,0)+coalesce((p->>'infants')::integer,0)+coalesce((p->>'complimentary_count')::integer,0);
  if v_total_pax <= 0 then raise exception 'أدخل عدد الركاب بما فيهم COMPLIMENTARY'; end if;
  if coalesce((p->>'complimentary_count')::integer,0) < 0 then raise exception 'عدد COMPLIMENTARY لا يمكن أن يكون سالباً'; end if;
  if coalesce((p->>'photo_juice_fee')::numeric,100) < 0 then raise exception 'رسوم التصوير والعصير لا يمكن أن تكون سالبة'; end if;
  if coalesce(p->>'customer_language','en') not in ('ar','en','ru','it') then raise exception 'لغة العميل غير مدعومة'; end if;
  if v_pay_amount < 0 then raise exception 'مبلغ التحصيل لا يمكن أن يكون سالباً'; end if;
  if v_pay_amount > 0 and (v_pay_currency is null or v_pay_currency not in ('EGP','EUR','USD','GBP','JOD')) then raise exception 'اختر عملة صحيحة للتحصيل'; end if;
  if v_reception is not null and not exists(select 1 from public.hotel_receptions r where r.id=v_reception and r.hotel_id=(p->>'hotel_id')::uuid and r.is_active) then raise exception 'نقطة الاستقبال لا تتبع الفندق المختار أو غير مفعلة'; end if;
  select licensed_capacity into v_capacity from public.boats where id=(p->>'boat_id')::uuid and is_active=true;
  if not found then raise exception 'المركب غير موجود أو غير مفعل'; end if;
  if v_capacity is not null and v_total_pax > v_capacity then raise exception 'عدد الركاب يتجاوز السعة المرخصة للمركب'; end if;
  perform pg_advisory_xact_lock(hashtextextended((p->>'trip_date')||(p->>'boat_id'),0));
  select id into v_trip from trips where trip_date=(p->>'trip_date')::date and boat_id=(p->>'boat_id')::uuid limit 1;
  if v_trip is null then
    insert into trips(trip_date,boat_id,trip_type,status,pier_fee)
    values((p->>'trip_date')::date,(p->>'boat_id')::uuid,'regular','scheduled',5000) returning id into v_trip;
  end if;
  b := jsonb_populate_record(null::bookings,p);
  insert into bookings(trip_id,office_id,hotel_id,client_id,client_name,client_phone,adults,children,infants,complimentary_count,pickup_time,currency,unit_price,photo_juice_fee,special_requests,notes,status,customer_language,reception_id)
  values(v_trip,b.office_id,b.hotel_id,b.client_id,b.client_name,b.client_phone,b.adults,b.children,b.infants,coalesce(b.complimentary_count,0),b.pickup_time,b.currency,b.unit_price,coalesce(b.photo_juice_fee,100),b.special_requests,b.notes,'confirmed',coalesce(p->>'customer_language','en'),v_reception)
  returning id,booking_no::text into v_id,v_no;
  insert into transfers(trip_id,booking_id,pickup_hotel_id,reception_id,pickup_time,passenger_count,direction,status,notes)
  values(v_trip,v_id,b.hotel_id,v_reception,b.pickup_time,v_total_pax,'round_trip','planned','Auto-created from booking SC-'||v_no);
  if v_pay_amount > 0 then
    insert into payments(office_id,booking_id,amount,currency,received_by,notes)
    values(b.office_id,v_id,v_pay_amount,v_pay_currency,auth.uid(),'تحصيل مرتبط بالحجز SC-'||v_no);
  end if;
  return v_no;
end;
$function$;
