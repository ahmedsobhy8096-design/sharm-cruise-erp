-- Separate outbound/return transfer rows, count vehicle capacity once, and approve both legs together.
drop index if exists public.transfers_one_active_booking_per_vehicle;
create unique index transfers_one_active_booking_per_vehicle on public.transfers(booking_id,vehicle_id,direction) where booking_id is not null and vehicle_id is not null and status<>'cancelled';

CREATE OR REPLACE FUNCTION public.create_multi_vehicle_dispatch_suggestions(p_trip_id uuid, p_routes jsonb)
 RETURNS uuid[]
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_role text;
  v_route jsonb;
  v_vehicle public.vehicles%rowtype;
  v_booking public.bookings%rowtype;
  v_plan_id uuid;
  v_plan_ids uuid[] := '{}';
  v_booking_ids uuid[] := '{}';
  v_route_booking_ids uuid[];
  v_vehicle_ids uuid[] := '{}';
  v_ordered_hotel_ids uuid[];
  v_expected_hotel_ids uuid[];
  v_pax integer;
  v_sequence integer;
  v_existing_id uuid;
  v_geometry jsonb;
  v_distance integer;
  v_duration integer;
  v_capacity integer;
  v_existing_assigned_pax integer;
begin
  if v_user is null then raise exception 'يلزم تسجيل الدخول'; end if;
  select role into v_role from public.user_profiles where user_id=v_user and is_active=true;
  if v_role not in ('manager','operations') then raise exception 'ليس لديك صلاحية حفظ مقترحات التوزيع'; end if;
  if jsonb_typeof(p_routes)<>'array' or jsonb_array_length(p_routes)<1 then raise exception 'لا توجد مجموعات سيارات للحفظ'; end if;
  if jsonb_array_length(p_routes)>20 then raise exception 'عدد السيارات في المقترح أكبر من الحد المسموح'; end if;
  perform 1 from public.trips where id=p_trip_id for update;
  if not found then raise exception 'الرحلة غير موجودة'; end if;

  for v_route in select value from jsonb_array_elements(p_routes)
  loop
    if not (v_route ? 'vehicle_id' and v_route ? 'booking_ids' and v_route ? 'geometry' and v_route ? 'ordered_hotel_ids') then
      raise exception 'بيانات إحدى مجموعات السيارات أو ترتيب الفنادق غير مكتمل';
    end if;
    if jsonb_typeof(v_route->'booking_ids')<>'array' or jsonb_array_length(v_route->'booking_ids')<1 then
      raise exception 'كل سيارة يجب أن تحتوي على حجز واحد على الأقل';
    end if;
    if jsonb_typeof(v_route->'ordered_hotel_ids')<>'array' or jsonb_array_length(v_route->'ordered_hotel_ids')<1 then
      raise exception 'ترتيب فنادق إحدى السيارات غير صحيح';
    end if;
    v_route_booking_ids:=array(select jsonb_array_elements_text(v_route->'booking_ids')::uuid);
    v_ordered_hotel_ids:=array(select jsonb_array_elements_text(v_route->'ordered_hotel_ids')::uuid);
    if cardinality(v_route_booking_ids)<>(select count(distinct x) from unnest(v_route_booking_ids) x) then raise exception 'يوجد حجز مكرر داخل مجموعة سيارة'; end if;
    if v_route_booking_ids && v_booking_ids then raise exception 'لا يمكن توزيع الحجز على أكثر من سيارة'; end if;
    v_booking_ids:=v_booking_ids||v_route_booking_ids;
    if cardinality(v_ordered_hotel_ids)<>(select count(distinct x) from unnest(v_ordered_hotel_ids) x) then raise exception 'يوجد فندق مكرر في ترتيب المسار'; end if;

    if (v_route->>'vehicle_id')::uuid=any(v_vehicle_ids) then raise exception 'السيارة مكررة في المقترح'; end if;
    v_vehicle_ids:=array_append(v_vehicle_ids,(v_route->>'vehicle_id')::uuid);
    select * into v_vehicle from public.vehicles where id=(v_route->>'vehicle_id')::uuid and is_active=true for share;
    if not found or v_vehicle.capacity is null or v_vehicle.capacity<1 then raise exception 'إحدى السيارات غير نشطة أو سعتها غير مسجلة'; end if;
    v_capacity:=(v_route->>'capacity_snapshot')::integer;
    if v_capacity<>v_vehicle.capacity then raise exception 'سعة إحدى السيارات تغيرت؛ أعد حساب التوزيع'; end if;

    if exists(
      select 1 from unnest(v_route_booking_ids) x(id)
      left join public.bookings b on b.id=x.id
      left join public.hotels h on h.id=b.hotel_id
      where b.id is null or b.trip_id<>p_trip_id or b.status<>'confirmed'
        or h.id is null or h.geocode_status<>'verified' or h.latitude is null or h.longitude is null
    ) then raise exception 'يوجد حجز غير مؤكد أو فندق بلا إحداثيات معتمدة أو حجز لا يخص الرحلة'; end if;

    select coalesce(sum(b.adults+b.children+b.infants),0)::integer,array_agg(distinct b.hotel_id order by b.hotel_id)
      into v_pax,v_expected_hotel_ids from public.bookings b where b.id=any(v_route_booking_ids);
    if v_pax<>(v_route->>'passenger_total')::integer then raise exception 'عدد ركاب إحدى السيارات تغير؛ أعد حساب التوزيع'; end if;
    if v_pax>v_vehicle.capacity then raise exception 'عدد ركاب إحدى السيارات يتجاوز سعتها'; end if;
    select coalesce(sum(t.passenger_count),0)::integer into v_existing_assigned_pax
    from public.transfers t
    where t.trip_id=p_trip_id and t.vehicle_id=v_vehicle.id
      and t.status in ('assigned','picked_up','completed')
      and t.direction in ('outbound','round_trip')
      and not (t.booking_id=any(v_route_booking_ids));
    if v_existing_assigned_pax+v_pax>v_vehicle.capacity then
      raise exception 'السعة المتبقية للسيارة لا تكفي: عليها % راكبًا بالفعل، والمجموعة الجديدة %، والسعة %',
        v_existing_assigned_pax,v_pax,v_vehicle.capacity;
    end if;
    if cardinality(v_ordered_hotel_ids)<>cardinality(v_expected_hotel_ids)
      or not(v_ordered_hotel_ids@>v_expected_hotel_ids and v_expected_hotel_ids@>v_ordered_hotel_ids) then
      raise exception 'ترتيب الفنادق لا يطابق فنادق حجوزات السيارة';
    end if;
    v_geometry:=v_route->'geometry';
    if v_geometry is null or jsonb_typeof(v_geometry)<>'object' then raise exception 'هندسة مسار إحدى السيارات غير صحيحة'; end if;
    v_distance:=(v_route->>'distance_m')::integer;
    v_duration:=(v_route->>'duration_s')::integer;
    if v_distance is null or v_distance<0 or v_duration is null or v_duration<0 then raise exception 'المسافة أو الزمن غير صحيح'; end if;
  end loop;

  if exists(select 1 from public.transfers t where t.trip_id=p_trip_id and t.booking_id=any(v_booking_ids) and t.status not in ('planned','cancelled')) then
    raise exception 'يوجد حجز له ترانسفير بدأ تنفيذه أو اكتمل؛ لم يتم حفظ أي تغيير';
  end if;

  for v_route in select value from jsonb_array_elements(p_routes)
  loop
    v_route_booking_ids:=array(select jsonb_array_elements_text(v_route->'booking_ids')::uuid);
    v_ordered_hotel_ids:=array(select jsonb_array_elements_text(v_route->'ordered_hotel_ids')::uuid);
    select * into v_vehicle from public.vehicles where id=(v_route->>'vehicle_id')::uuid;
    select coalesce(sum(b.adults+b.children+b.infants),0)::integer into v_pax from public.bookings b where b.id=any(v_route_booking_ids);

    update public.dispatch_route_plans set status='cancelled',updated_at=now()
    where trip_id=p_trip_id and vehicle_id=v_vehicle.id and status='suggested' and leg in ('outbound','return');

    insert into public.dispatch_route_plans(
      trip_id,vehicle_id,leg,status,algorithm_version,route_provider,ordered_stop_ids,
      route_geometry,total_distance_m,estimated_duration_s,passenger_total,capacity_snapshot,
      warnings,created_by,notes
    ) values(
      p_trip_id,v_vehicle.id,'outbound','suggested','osrm-multi-vehicle-v3','osrm',v_ordered_hotel_ids,
      v_route->'geometry',(v_route->>'distance_m')::integer,(v_route->>'duration_s')::integer,
      v_pax,v_vehicle.capacity,jsonb_build_array('ترتيب الفنادق محفوظ من مسار الطرق؛ معاينة OSRM عامة؛ يحتاج مراجعة بشرية قبل الاعتماد'),
      v_user,'Multi-vehicle suggestion; not approved'
    ) returning id into v_plan_id;
    v_plan_ids:=array_append(v_plan_ids,v_plan_id);

    for v_booking in
      select b.* from unnest(v_route_booking_ids) with ordinality u(id,ord)
      join public.bookings b on b.id=u.id order by u.ord
    loop
      v_sequence:=array_position(v_ordered_hotel_ids,v_booking.hotel_id);
      select t.id into v_existing_id from public.transfers t
      where t.trip_id=p_trip_id and t.booking_id=v_booking.id order by t.created_at desc limit 1 for update;
      if v_existing_id is not null then
        update public.transfers set status='cancelled',notes=concat_ws(E'\\n',nullif(notes,''),'Superseded by new suggested route plan')
        where trip_id=p_trip_id and booking_id=v_booking.id and id<>v_existing_id and status='planned';
        update public.transfers set vehicle_id=v_vehicle.id,pickup_hotel_id=v_booking.hotel_id,
          pickup_time=v_booking.pickup_time,passenger_count=v_booking.adults+v_booking.children+v_booking.infants,
          direction='outbound',status='planned',route_plan_id=v_plan_id,route_sequence=v_sequence,
          notes=concat_ws(E'\\n',nullif(notes,''),'Suggested multi-vehicle route; not approved')
        where id=v_existing_id;
      else
        insert into public.transfers(trip_id,booking_id,vehicle_id,pickup_hotel_id,pickup_time,passenger_count,direction,status,route_plan_id,route_sequence,notes)
        values(p_trip_id,v_booking.id,v_vehicle.id,v_booking.hotel_id,v_booking.pickup_time,
          v_booking.adults+v_booking.children+v_booking.infants,'outbound','planned',v_plan_id,v_sequence,'Suggested multi-vehicle route; not approved');
      end if;
    end loop;
  end loop;
  return v_plan_ids;
end;
$function$
;
revoke all on function public.create_multi_vehicle_dispatch_suggestions(uuid,jsonb) from public, anon;
grant execute on function public.create_multi_vehicle_dispatch_suggestions(uuid,jsonb) to authenticated;

CREATE OR REPLACE FUNCTION public.create_multi_vehicle_round_trip_dispatch_suggestions(p_trip_id uuid, p_routes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
 v_user uuid:=auth.uid(); v_role text; v_route jsonb; v_outbound_ids uuid[]; v_return_ids uuid[]:='{}'; v_return_id uuid;
 v_vehicle public.vehicles%rowtype; v_booking public.bookings%rowtype; v_booking_ids uuid[]; v_outbound_hotel_ids uuid[]; v_return_hotel_ids uuid[]; v_total_pax integer; v_sequence integer;
begin
 if v_user is null then raise exception 'يلزم تسجيل الدخول'; end if;
 select role into v_role from public.user_profiles where user_id=v_user and is_active=true;
 if v_role not in ('manager','operations') then raise exception 'ليس لديك صلاحية حفظ مقترحات التوزيع'; end if;
 if jsonb_typeof(p_routes)<>'array' or jsonb_array_length(p_routes)<1 then raise exception 'لا توجد مسارات للحفظ'; end if;
 select public.create_multi_vehicle_dispatch_suggestions(p_trip_id,coalesce(jsonb_agg(jsonb_build_object(
  'vehicle_id',r.value->'vehicle_id','booking_ids',r.value->'booking_ids','ordered_hotel_ids',r.value->'outbound_hotel_ids',
  'geometry',r.value->'outbound_geometry','distance_m',r.value->'outbound_distance_m','duration_s',r.value->'outbound_duration_s',
  'passenger_total',r.value->'passenger_total','capacity_snapshot',r.value->'capacity_snapshot')),'[]'::jsonb))
 into v_outbound_ids from jsonb_array_elements(p_routes) r(value);
 for v_route in select value from jsonb_array_elements(p_routes) loop
  if jsonb_typeof(v_route->'return_geometry')<>'object' or coalesce((v_route->>'return_distance_m')::integer,-1)<0
    or coalesce((v_route->>'return_duration_s')::integer,-1)<0 or jsonb_typeof(v_route->'return_hotel_ids')<>'array'
    or jsonb_typeof(v_route->'outbound_hotel_ids')<>'array' then raise exception 'بيانات مسار الذهاب أو العودة غير مكتملة'; end if;
  v_booking_ids:=array(select jsonb_array_elements_text(v_route->'booking_ids')::uuid);
  v_outbound_hotel_ids:=array(select jsonb_array_elements_text(v_route->'outbound_hotel_ids')::uuid);
  v_return_hotel_ids:=array(select jsonb_array_elements_text(v_route->'return_hotel_ids')::uuid);
  if cardinality(v_outbound_hotel_ids)<1 or cardinality(v_return_hotel_ids)<>cardinality(v_outbound_hotel_ids)
    or v_return_hotel_ids<>array(select x from unnest(v_outbound_hotel_ids) with ordinality q(x,n) order by n desc)
    then raise exception 'ترتيب العودة يجب أن يعكس نفس فنادق الذهاب'; end if;
  select * into v_vehicle from public.vehicles where id=(v_route->>'vehicle_id')::uuid and is_active=true;
  if not found then raise exception 'إحدى السيارات لم تعد نشطة'; end if;
  select coalesce(sum(b.adults+b.children+b.infants),0)::integer into v_total_pax from public.bookings b where b.id=any(v_booking_ids);
  update public.dispatch_route_plans set status='cancelled',updated_at=now()
   where trip_id=p_trip_id and vehicle_id=v_vehicle.id and leg='return' and status='suggested';
  insert into public.dispatch_route_plans(
   trip_id,vehicle_id,leg,status,algorithm_version,route_provider,ordered_stop_ids,route_geometry,total_distance_m,
   estimated_duration_s,passenger_total,capacity_snapshot,warnings,created_by,notes
  ) values(p_trip_id,v_vehicle.id,'return','suggested','osrm-round-trip-v3','osrm',v_return_hotel_ids,v_route->'return_geometry',
   (v_route->>'return_distance_m')::integer,(v_route->>'return_duration_s')::integer,v_total_pax,v_vehicle.capacity,
   jsonb_build_array('مسار عودة من وطنية مارينا إلى فنادق نفس ركاب السيارة؛ يحتاج مراجعة قبل الاعتماد'),
   v_user,'Return route suggestion; no fixed departure time') returning id into v_return_id;
  v_return_ids:=array_append(v_return_ids,v_return_id);
  for v_booking in
    select b.* from unnest(v_booking_ids) with ordinality u(id,ord)
    join public.bookings b on b.id=u.id order by u.ord
  loop
    v_sequence:=array_position(v_return_hotel_ids,v_booking.hotel_id);
    insert into public.transfers(
      trip_id,booking_id,vehicle_id,pickup_hotel_id,pickup_time,passenger_count,
      direction,status,route_plan_id,route_sequence,notes
    ) values(
      p_trip_id,v_booking.id,v_vehicle.id,v_booking.hotel_id,null,
      v_booking.adults+v_booking.children+v_booking.infants,
      'return','planned',v_return_id,v_sequence,'Suggested return route; not approved'
    );
  end loop;
 end loop;
 return jsonb_build_object('outbound_plan_ids',to_jsonb(v_outbound_ids),'return_plan_ids',to_jsonb(v_return_ids));
end; $function$
;
revoke all on function public.create_multi_vehicle_round_trip_dispatch_suggestions(uuid,jsonb) from public, anon;
grant execute on function public.create_multi_vehicle_round_trip_dispatch_suggestions(uuid,jsonb) to authenticated;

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

  return jsonb_build_object('outbound_plan_id',v_plan.id,'return_plan_id',v_return.id,
    'assigned_bookings',v_count,'passenger_total',v_pax,'vehicle_id',v_vehicle.id);
end;
$function$
;
revoke all on function public.approve_dispatch_route_plan(uuid) from public, anon;
grant execute on function public.approve_dispatch_route_plan(uuid) to authenticated;
