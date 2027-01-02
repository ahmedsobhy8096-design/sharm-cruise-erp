CREATE OR REPLACE FUNCTION public.approve_dispatch_route_plan(p_plan_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_role text;
  v_plan public.dispatch_route_plans%rowtype;
  v_return public.dispatch_route_plans%rowtype;
  v_vehicle public.vehicles%rowtype;
  v_count integer;
  v_pax integer;
  v_return_count integer;
  v_return_pax integer;
  v_outbound_bookings uuid[];
  v_return_bookings uuid[];
  v_return_hotels uuid[];
  v_other_pax integer;
  v_expected_hotels uuid[];
  v_return_expected uuid[];
begin
  if v_user is null then raise exception 'يلزم تسجيل الدخول'; end if;
  select role into v_role from public.user_profiles where user_id=v_user and is_active=true;
  if v_role not in ('manager','operations') then raise exception 'اعتماد مسارات الترانسفير متاح للمدير والتشغيل فقط'; end if;

  select * into v_plan from public.dispatch_route_plans where id=p_plan_id for update;
  if not found then raise exception 'مقترح المسار غير موجود'; end if;
  if v_plan.leg<>'outbound' then raise exception 'اعتماد الذهاب والعودة يبدأ من مقترح الذهاب'; end if;
  if v_plan.status<>'suggested' then raise exception 'المقترح ليس في حالة انتظار الاعتماد'; end if;
  perform 1 from public.trips where id=v_plan.trip_id for update;

  select * into v_return from public.dispatch_route_plans
  where trip_id=v_plan.trip_id and vehicle_id=v_plan.vehicle_id and leg='return'
  order by created_at desc limit 1 for update;
  if not found or v_return.status<>'suggested' then raise exception 'مقترح العودة المقابل غير موجود أو لم يعد في حالة انتظار'; end if;
  if v_return.passenger_total<>v_plan.passenger_total or v_return.capacity_snapshot<>v_plan.capacity_snapshot then
    raise exception 'بيانات الذهاب والعودة لا تتطابق؛ أعد حساب المسار';
  end if;

  select * into v_vehicle from public.vehicles where id=v_plan.vehicle_id and is_active=true for share;
  if not found or v_vehicle.capacity is null or v_vehicle.capacity<1 then raise exception 'السيارة غير نشطة أو سعتها غير صالحة'; end if;
  if v_vehicle.capacity<>v_plan.capacity_snapshot then raise exception 'سعة السيارة تغيرت؛ أعد حساب التوزيع'; end if;

  select count(*),coalesce(sum(t.passenger_count),0)::integer,
         array_agg(distinct t.pickup_hotel_id order by t.pickup_hotel_id),
         array_agg(t.booking_id order by t.booking_id)
    into v_count,v_pax,v_expected_hotels,v_outbound_bookings
  from public.transfers t where t.route_plan_id=v_plan.id and t.trip_id=v_plan.trip_id
    and t.vehicle_id=v_plan.vehicle_id and t.direction='outbound' and t.status='planned';
  if v_count<1 or v_pax<>v_plan.passenger_total then raise exception 'تكليفات الذهاب تغيرت؛ أعد حساب المعاينة'; end if;
  select count(*),coalesce(sum(t.passenger_count),0)::integer,
         array_agg(distinct t.pickup_hotel_id order by t.pickup_hotel_id),
         array_agg(t.booking_id order by t.booking_id)
    into v_return_count,v_return_pax,v_return_hotels,v_return_bookings
  from public.transfers t where t.route_plan_id=v_return.id and t.trip_id=v_plan.trip_id
    and t.vehicle_id=v_plan.vehicle_id and t.direction='return' and t.status='planned';
  if v_return_count<>v_count or v_return_pax<>v_pax or v_return_bookings<>v_outbound_bookings then
    raise exception 'تكليفات العودة لا تطابق نفس ركاب الذهاب؛ أعد حساب المعاينة';
  end if;
  if v_pax>v_vehicle.capacity then raise exception 'عدد الركاب يتجاوز سعة السيارة'; end if;

  if exists(
    select 1 from public.transfers t
    join public.bookings b on b.id=t.booking_id
    join public.hotels h on h.id=t.pickup_hotel_id
    where t.route_plan_id in (v_plan.id,v_return.id) and (b.status<>'confirmed' or b.trip_id<>v_plan.trip_id
      or h.geocode_status<>'verified' or h.latitude is null or h.longitude is null)
  ) then raise exception 'تغير حجز أو موقع فندق؛ لا يمكن اعتماد المسار'; end if;

  if exists(
    select 1 from public.transfers t join public.bookings b on b.id=t.booking_id
    where t.route_plan_id=v_plan.id and t.direction='outbound' and
      (t.pickup_hotel_id<>b.hotel_id
       or t.passenger_count<>(b.adults+b.children+b.infants+coalesce(b.complimentary_count,0))
       or t.pickup_time is distinct from b.pickup_time)
  ) then raise exception 'بيانات ركاب أو فندق أو موعد البيك أب تغيرت بعد إنشاء المقترح؛ أعد حساب التوزيع'; end if;

  if exists(
    select 1 from public.transfers t join public.bookings b on b.id=t.booking_id
    where t.route_plan_id=v_return.id and t.direction='return' and
      (t.pickup_hotel_id<>b.hotel_id
       or t.passenger_count<>(b.adults+b.children+b.infants+coalesce(b.complimentary_count,0)))
  ) then raise exception 'بيانات ركاب أو فندق العودة لا تطابق الحجز الحالي؛ أعد حساب التوزيع'; end if;

  if exists(
    select 1 from public.transfers t
    join public.transfers current_route on current_route.route_plan_id=v_plan.id and current_route.booking_id=t.booking_id
    where t.trip_id=v_plan.trip_id and t.id<>current_route.id and t.route_plan_id not in (v_plan.id,v_return.id) and t.status in ('assigned','picked_up','completed')
  ) then raise exception 'أحد الحجوزات له تكليف آخر نشط؛ راجع التوزيع'; end if;

  select coalesce(sum(t.passenger_count),0)::integer into v_other_pax
  from public.transfers t
  where t.trip_id=v_plan.trip_id and t.vehicle_id=v_plan.vehicle_id
    and t.status in ('assigned','picked_up','completed') and t.direction in ('outbound','round_trip') and t.route_plan_id is distinct from v_plan.id;
  if v_other_pax+v_pax>v_vehicle.capacity then raise exception 'الاعتمادات الحالية مع هذا المسار تتجاوز سعة السيارة'; end if;

  if cardinality(v_expected_hotels)<>cardinality(v_plan.ordered_stop_ids)
    or not (v_expected_hotels @> v_plan.ordered_stop_ids and v_plan.ordered_stop_ids @> v_expected_hotels) then
    raise exception 'قائمة محطات الذهاب لا تطابق تكليفات الحجوزات';
  end if;
  v_return_expected := array(select x from unnest(v_plan.ordered_stop_ids) with ordinality q(x,n) order by n desc);
  if v_return.ordered_stop_ids<>v_return_expected then raise exception 'ترتيب العودة لا يعكس ترتيب فنادق الذهاب'; end if;
  if cardinality(v_return_hotels)<>cardinality(v_return.ordered_stop_ids)
    or not(v_return_hotels@>v_return.ordered_stop_ids and v_return.ordered_stop_ids@>v_return_hotels) then
    raise exception 'محطات العودة لا تطابق فنادق نفس ركاب السيارة';
  end if;
  if exists(select 1 from public.transfers t where t.route_plan_id=v_plan.id
    and t.route_sequence<>array_position(v_plan.ordered_stop_ids,t.pickup_hotel_id)) then
    raise exception 'ترتيب تكليفات الذهاب غير مطابق للمسار المحفوظ';
  end if;
  if exists(select 1 from public.transfers t where t.route_plan_id=v_return.id
    and t.route_sequence<>array_position(v_return.ordered_stop_ids,t.pickup_hotel_id)) then
    raise exception 'ترتيب تكليفات العودة غير مطابق للمسار المحفوظ';
  end if;

  update public.dispatch_route_plans set status='approved',approved_by=v_user,approved_at=now(),updated_at=now()
  where id in (v_plan.id,v_return.id);
  update public.transfers set status='assigned',
    notes=concat_ws(E'\n',nullif(notes,''),'Route approved by operations')
  where route_plan_id=v_plan.id and status='planned';
  update public.transfers set status='assigned',
    notes=concat_ws(E'\\n',nullif(notes,''),'Return route approved by operations')
  where route_plan_id=v_return.id and status='planned';

  insert into public.audit_log(table_name,record_id,action,old_data,new_data,changed_by)
  values('dispatch_route_plans',v_plan.id,'approve_round_trip',
    jsonb_build_object('outbound_status','suggested','return_status','suggested'),
    jsonb_build_object('outbound_status','approved','return_status','approved','vehicle_id',v_plan.vehicle_id,
      'trip_id',v_plan.trip_id,'passenger_total',v_pax,'assigned_bookings',v_count,'return_plan_id',v_return.id),v_user);

  return jsonb_build_object('outbound_plan_id',v_plan.id,'return_plan_id',v_return.id,
    'assigned_bookings',v_count,'passenger_total',v_pax,'vehicle_id',v_vehicle.id);
end;
$function$

