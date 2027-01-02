-- Atomic multi-vehicle route suggestion save.
create or replace function public.create_multi_vehicle_dispatch_suggestions(
  p_trip_id uuid,
  p_routes jsonb
) returns uuid[]
language plpgsql
security definer
set search_path = public, auth
as $$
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
  v_total integer;
  v_pax integer;
  v_sequence integer;
  v_existing_id uuid;
  v_geometry jsonb;
  v_distance integer;
  v_duration integer;
  v_capacity integer;
begin
  if v_user is null then raise exception 'يلزم تسجيل الدخول'; end if;
  select role into v_role from public.user_profiles where user_id=v_user and is_active=true;
  if v_role not in ('manager','operations') then raise exception 'ليس لديك صلاحية حفظ مقترحات التوزيع'; end if;
  if jsonb_typeof(p_routes) <> 'array' or jsonb_array_length(p_routes)<1 then raise exception 'لا توجد مجموعات سيارات للحفظ'; end if;
  if jsonb_array_length(p_routes)>20 then raise exception 'عدد السيارات في المقترح أكبر من الحد المسموح'; end if;

  for v_route in select value from jsonb_array_elements(p_routes)
  loop
    if not (v_route ? 'vehicle_id' and v_route ? 'booking_ids' and v_route ? 'geometry') then
      raise exception 'بيانات إحدى مجموعات السيارات غير مكتملة';
    end if;
    if jsonb_typeof(v_route->'booking_ids') <> 'array' or jsonb_array_length(v_route->'booking_ids')<1 then
      raise exception 'كل سيارة يجب أن تحتوي على حجز واحد على الأقل';
    end if;
    v_route_booking_ids := array(select jsonb_array_elements_text(v_route->'booking_ids')::uuid);
    if cardinality(v_route_booking_ids) <> (select count(distinct x) from unnest(v_route_booking_ids) x) then raise exception 'يوجد حجز مكرر داخل مجموعة سيارة'; end if;
    if v_route_booking_ids && v_booking_ids then raise exception 'لا يمكن توزيع الحجز على أكثر من سيارة'; end if;
    v_booking_ids := v_booking_ids || v_route_booking_ids;

    if (v_route->>'vehicle_id')::uuid = any(v_vehicle_ids) then raise exception 'السيارة مكررة في المقترح'; end if;
    v_vehicle_ids := array_append(v_vehicle_ids,(v_route->>'vehicle_id')::uuid);
    select * into v_vehicle from public.vehicles where id=(v_route->>'vehicle_id')::uuid and is_active=true for share;
    if not found or v_vehicle.capacity is null or v_vehicle.capacity<1 then raise exception 'إحدى السيارات غير نشطة أو سعتها غير مسجلة'; end if;
    v_capacity := (v_route->>'capacity_snapshot')::integer;
    if v_capacity <> v_vehicle.capacity then raise exception 'سعة إحدى السيارات تغيرت؛ أعد حساب التوزيع'; end if;

    if exists(
      select 1 from unnest(v_route_booking_ids) x(id)
      left join public.bookings b on b.id=x.id
      left join public.hotels h on h.id=b.hotel_id
      where b.id is null or b.trip_id<>p_trip_id or b.status<>'confirmed'
        or h.id is null or h.geocode_status<>'verified' or h.latitude is null or h.longitude is null
    ) then raise exception 'يوجد حجز غير مؤكد أو فندق بلا إحداثيات معتمدة أو حجز لا يخص الرحلة'; end if;

    select coalesce(sum(b.adults+b.children+b.infants),0)::integer into v_pax
    from public.bookings b where b.id=any(v_route_booking_ids);
    if v_pax <> (v_route->>'passenger_total')::integer then raise exception 'عدد ركاب إحدى السيارات تغير؛ أعد حساب التوزيع'; end if;
    if v_pax>v_vehicle.capacity then raise exception 'عدد ركاب إحدى السيارات يتجاوز سعتها'; end if;

    v_geometry := v_route->'geometry';
    if v_geometry is null or jsonb_typeof(v_geometry)<>'object' then raise exception 'هندسة مسار إحدى السيارات غير صحيحة'; end if;
    v_distance := (v_route->>'distance_m')::integer;
    v_duration := (v_route->>'duration_s')::integer;
    if v_distance is null or v_distance<0 or v_duration is null or v_duration<0 then raise exception 'المسافة أو الزمن غير صحيح'; end if;
  end loop;

  if exists(
    select 1 from public.transfers t
    where t.trip_id=p_trip_id and t.booking_id=any(v_booking_ids)
      and t.status not in ('planned','cancelled')
  ) then raise exception 'يوجد حجز له ترانسفير بدأ تنفيذه أو اكتمل؛ لم يتم حفظ أي تغيير'; end if;

  v_total := cardinality(v_booking_ids);
  if exists(select 1 from unnest(v_booking_ids) x(id) left join public.bookings b on b.id=x.id where b.id is null) then
    raise exception 'بعض الحجوزات غير موجودة';
  end if;

  for v_route in select value from jsonb_array_elements(p_routes)
  loop
    v_route_booking_ids := array(select jsonb_array_elements_text(v_route->'booking_ids')::uuid);
    select * into v_vehicle from public.vehicles where id=(v_route->>'vehicle_id')::uuid;
    select coalesce(sum(b.adults+b.children+b.infants),0)::integer into v_pax
    from public.bookings b where b.id=any(v_route_booking_ids);

    insert into public.dispatch_route_plans(
      trip_id,vehicle_id,leg,status,algorithm_version,route_provider,ordered_stop_ids,
      route_geometry,total_distance_m,estimated_duration_s,passenger_total,capacity_snapshot,
      warnings,created_by,notes
    )
    select p_trip_id,v_vehicle.id,'outbound','suggested','osrm-multi-vehicle-v1','osrm',
      array(
        select stops.hotel_id from (
          select b.hotel_id,min(u.ord) as first_ord
          from unnest(v_route_booking_ids) with ordinality u(id,ord)
          join public.bookings b on b.id=u.id
          group by b.hotel_id
        ) stops order by stops.first_ord
      ),
      v_route->'geometry',(v_route->>'distance_m')::integer,(v_route->>'duration_s')::integer,
      v_pax,v_vehicle.capacity,
      jsonb_build_array('توزيع متعدد السيارات؛ معاينة OSRM عامة؛ يحتاج مراجعة بشرية قبل الاعتماد'),
      v_user,'Multi-vehicle suggestion; not approved'
    returning id into v_plan_id;
    v_plan_ids := array_append(v_plan_ids,v_plan_id);

    for v_booking in
      select b.* from unnest(v_route_booking_ids) with ordinality u(id,ord)
      join public.bookings b on b.id=u.id order by u.ord
    loop
      select ranked.stop_sequence into v_sequence
      from (
        select stops.hotel_id,dense_rank() over(order by stops.first_ord)::integer as stop_sequence
        from (
          select b2.hotel_id,min(u2.ord) as first_ord
          from unnest(v_route_booking_ids) with ordinality u2(id,ord)
          join public.bookings b2 on b2.id=u2.id
          group by b2.hotel_id
        ) stops
      ) ranked where ranked.hotel_id=v_booking.hotel_id;

      select t.id into v_existing_id from public.transfers t
      where t.trip_id=p_trip_id and t.booking_id=v_booking.id
      order by t.created_at desc limit 1 for update;

      if v_existing_id is not null then
        update public.transfers set status='cancelled',notes=concat_ws(E'\n',nullif(notes,''),'Superseded by new suggested route plan')
        where trip_id=p_trip_id and booking_id=v_booking.id and id<>v_existing_id and status='planned';
        update public.transfers set vehicle_id=v_vehicle.id,pickup_hotel_id=v_booking.hotel_id,
          pickup_time=v_booking.pickup_time,passenger_count=v_booking.adults+v_booking.children+v_booking.infants,
          direction='outbound',status='planned',route_plan_id=v_plan_id,route_sequence=v_sequence,
          notes=concat_ws(E'\n',nullif(notes,''),'Suggested multi-vehicle route; not approved')
        where id=v_existing_id;
      else
        insert into public.transfers(trip_id,booking_id,vehicle_id,pickup_hotel_id,pickup_time,
          passenger_count,direction,status,route_plan_id,route_sequence,notes)
        values(p_trip_id,v_booking.id,v_vehicle.id,v_booking.hotel_id,v_booking.pickup_time,
          v_booking.adults+v_booking.children+v_booking.infants,'outbound','planned',v_plan_id,v_sequence,
          'Suggested multi-vehicle route; not approved');
      end if;
    end loop;
  end loop;
  return v_plan_ids;
end;
$$;
revoke all on function public.create_multi_vehicle_dispatch_suggestions(uuid,jsonb) from public;
grant execute on function public.create_multi_vehicle_dispatch_suggestions(uuid,jsonb) to authenticated;
