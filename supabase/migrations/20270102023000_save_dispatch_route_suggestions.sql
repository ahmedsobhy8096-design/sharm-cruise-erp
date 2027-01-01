-- Save a reviewed route preview as a suggested dispatch plan.
-- This RPC is atomic and never approves/activates the plan.
create or replace function public.create_dispatch_route_suggestion(
  p_trip_id uuid,
  p_vehicle_id uuid,
  p_booking_ids uuid[],
  p_route_geometry jsonb,
  p_total_distance_m integer,
  p_estimated_duration_s integer,
  p_passenger_total integer,
  p_capacity_snapshot integer,
  p_notes text default null
) returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user uuid := auth.uid();
  v_role text;
  v_vehicle public.vehicles%rowtype;
  v_plan_id uuid;
  v_booking public.bookings%rowtype;
  v_pax integer;
  v_actual_total integer := 0;
  v_stop_sequence integer;
  v_existing public.transfers%rowtype;
begin
  if v_user is null then raise exception 'يلزم تسجيل الدخول'; end if;
  select role into v_role from public.user_profiles where user_id = v_user and is_active = true;
  if v_role not in ('manager','operations') then raise exception 'ليس لديك صلاحية حفظ مقترح التوزيع'; end if;
  if p_booking_ids is null or cardinality(p_booking_ids) = 0 then raise exception 'اختر حجوزات للحفظ'; end if;
  if cardinality(p_booking_ids) <> (select count(distinct x) from unnest(p_booking_ids) x) then raise exception 'يوجد حجز مكرر في القائمة'; end if;
  if p_total_distance_m is null or p_total_distance_m < 0 or p_estimated_duration_s is null or p_estimated_duration_s < 0 then raise exception 'بيانات المسافة أو الزمن غير صحيحة'; end if;
  if p_route_geometry is null or jsonb_typeof(p_route_geometry) <> 'object' then raise exception 'بيانات هندسة المسار غير صحيحة'; end if;
  select * into v_vehicle from public.vehicles where id = p_vehicle_id and is_active = true for share;
  if not found then raise exception 'السيارة غير موجودة أو غير نشطة'; end if;
  if v_vehicle.capacity is null or v_vehicle.capacity < 1 then raise exception 'سعة السيارة غير مسجلة'; end if;
  if p_capacity_snapshot <> v_vehicle.capacity then raise exception 'سعة السيارة تغيرت؛ أعد حساب المعاينة'; end if;
  if exists (
    select 1 from unnest(p_booking_ids) x(id)
    left join public.bookings b on b.id=x.id
    left join public.hotels h on h.id=b.hotel_id
    where b.id is null or b.trip_id <> p_trip_id or b.status <> 'confirmed'
       or h.id is null or h.geocode_status <> 'verified'
       or h.latitude is null or h.longitude is null
  ) then raise exception 'يوجد حجز غير مؤكد أو فندق بلا إحداثيات معتمدة أو حجز لا يخص الرحلة'; end if;
  select coalesce(sum(b.adults+b.children+b.infants),0)::integer into v_actual_total
  from public.bookings b where b.id = any(p_booking_ids);
  if v_actual_total <> p_passenger_total then raise exception 'عدد الركاب تغير؛ أعد حساب المعاينة'; end if;
  if v_actual_total > v_vehicle.capacity then raise exception 'عدد الركاب يتجاوز سعة السيارة'; end if;
  if exists(select 1 from public.transfers t where t.trip_id=p_trip_id and t.booking_id=any(p_booking_ids) and t.status not in ('planned','cancelled')) then
    raise exception 'يوجد حجز له ترانسفير بدأ تنفيذه أو اكتمل؛ لن يتم استبداله';
  end if;

  insert into public.dispatch_route_plans(
    trip_id,vehicle_id,leg,status,algorithm_version,route_provider,ordered_stop_ids,
    route_geometry,total_distance_m,estimated_duration_s,passenger_total,capacity_snapshot,
    warnings,created_by,notes
  )
  select p_trip_id,p_vehicle_id,'outbound','suggested','osrm-trip-v1','osrm',
    array(
      select stops.hotel_id from (
        select b.hotel_id,min(u.ord) as first_ord
        from unnest(p_booking_ids) with ordinality u(id,ord)
        join public.bookings b on b.id=u.id
        group by b.hotel_id
      ) stops order by stops.first_ord
    ),
    p_route_geometry,p_total_distance_m,p_estimated_duration_s,v_actual_total,v_vehicle.capacity,
    jsonb_build_array('زمن القيادة تقديري؛ معاينة OSRM عامة وليست اعتمادًا تشغيليًا'),
    v_user,p_notes
  returning id into v_plan_id;

  for v_booking in
    select b.* from unnest(p_booking_ids) with ordinality u(id,ord)
    join public.bookings b on b.id=u.id order by u.ord
  loop
    v_pax := v_booking.adults+v_booking.children+v_booking.infants;
    select ranked.stop_sequence into v_stop_sequence
    from (
      select stops.hotel_id,dense_rank() over(order by stops.first_ord)::integer as stop_sequence
      from (
        select b2.hotel_id,min(u2.ord) as first_ord
        from unnest(p_booking_ids) with ordinality u2(id,ord)
        join public.bookings b2 on b2.id=u2.id
        group by b2.hotel_id
      ) stops
    ) ranked
    where ranked.hotel_id=v_booking.hotel_id;

    select * into v_existing from public.transfers
    where trip_id=p_trip_id and booking_id=v_booking.id
    order by created_at desc limit 1 for update;

    if found then
      update public.transfers set
        vehicle_id=p_vehicle_id,pickup_hotel_id=v_booking.hotel_id,
        pickup_time=v_booking.pickup_time,passenger_count=v_pax,
        direction='outbound',status='planned',route_plan_id=v_plan_id,
        route_sequence=v_stop_sequence,notes=coalesce(notes,'') ||
          case when coalesce(notes,'')='' then '' else E'\n' end || 'Suggested route; not approved'
      where id=v_existing.id;
    else
      insert into public.transfers(
        trip_id,booking_id,vehicle_id,pickup_hotel_id,pickup_time,
        passenger_count,direction,status,route_plan_id,route_sequence,notes
      ) values (
        p_trip_id,v_booking.id,p_vehicle_id,v_booking.hotel_id,v_booking.pickup_time,
        v_pax,'outbound','planned',v_plan_id,v_stop_sequence,'Suggested route; not approved'
      );
    end if;
  end loop;
  return v_plan_id;
end;
$$;
revoke all on function public.create_dispatch_route_suggestion(uuid,uuid,uuid[],jsonb,integer,integer,integer,integer,text) from public;
grant execute on function public.create_dispatch_route_suggestion(uuid,uuid,uuid[],jsonb,integer,integer,integer,integer,text) to authenticated;
