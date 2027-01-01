-- Persist the scheduled marina departure for return dispatch plans.
alter table public.dispatch_route_plans
  add column if not exists scheduled_departure_time time;

create or replace function public.create_multi_vehicle_round_trip_dispatch_suggestions(
  p_trip_id uuid,
  p_routes jsonb
) returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user uuid := auth.uid();
  v_role text;
  v_route jsonb;
  v_outbound_ids uuid[];
  v_return_ids uuid[] := '{}';
  v_return_id uuid;
  v_vehicle public.vehicles%rowtype;
  v_booking_ids uuid[];
  v_total_pax integer;
begin
  if v_user is null then raise exception 'يلزم تسجيل الدخول'; end if;
  select role into v_role from public.user_profiles where user_id=v_user and is_active=true;
  if v_role not in ('manager','operations') then raise exception 'ليس لديك صلاحية حفظ مقترحات التوزيع'; end if;
  if jsonb_typeof(p_routes)<>'array' or jsonb_array_length(p_routes)<1 then raise exception 'لا توجد مسارات للحفظ'; end if;

  -- Reuse the existing fully validated atomic outbound saver.
  select public.create_multi_vehicle_dispatch_suggestions(
    p_trip_id,
    coalesce(jsonb_agg(jsonb_build_object(
      'vehicle_id',r.value->'vehicle_id',
      'booking_ids',r.value->'booking_ids',
      'geometry',r.value->'outbound_geometry',
      'distance_m',r.value->'outbound_distance_m',
      'duration_s',r.value->'outbound_duration_s',
      'passenger_total',r.value->'passenger_total',
      'capacity_snapshot',r.value->'capacity_snapshot'
    )),'[]'::jsonb)
  ) into v_outbound_ids
  from jsonb_array_elements(p_routes) r(value);

  for v_route in select value from jsonb_array_elements(p_routes)
  loop
    if v_route->'return_geometry' is null
      or jsonb_typeof(v_route->'return_geometry')<>'object'
      or coalesce((v_route->>'return_distance_m')::integer,-1)<0
      or coalesce((v_route->>'return_duration_s')::integer,-1)<0
      or jsonb_typeof(v_route->'return_hotel_ids')<>'array'
    then raise exception 'بيانات مسار العودة لإحدى السيارات غير مكتملة'; end if;

    v_booking_ids := array(select jsonb_array_elements_text(v_route->'booking_ids')::uuid);
    select * into v_vehicle from public.vehicles
      where id=(v_route->>'vehicle_id')::uuid and is_active=true;
    if not found then raise exception 'إحدى السيارات لم تعد نشطة'; end if;

    select coalesce(sum(b.adults+b.children+b.infants),0)::integer into v_total_pax
    from public.bookings b where b.id=any(v_booking_ids);

    if jsonb_array_length(v_route->'return_hotel_ids')<1 then
      raise exception 'مسار العودة يجب أن يحتوي على الفنادق';
    end if;

    insert into public.dispatch_route_plans(
      trip_id,vehicle_id,leg,status,algorithm_version,route_provider,ordered_stop_ids,
      route_geometry,total_distance_m,estimated_duration_s,passenger_total,capacity_snapshot,
      scheduled_departure_time,warnings,created_by,notes
    ) values (
      p_trip_id,v_vehicle.id,'return','suggested','osrm-round-trip-v1','osrm',
      array(select jsonb_array_elements_text(v_route->'return_hotel_ids')::uuid),
      v_route->'return_geometry',(v_route->>'return_distance_m')::integer,
      (v_route->>'return_duration_s')::integer,v_total_pax,v_vehicle.capacity,
      time '21:00',
      jsonb_build_array('مسار عودة من وطنية مارينا إلى الفنادق؛ معاينة OSRM عامة؛ يحتاج مراجعة بشرية قبل الاعتماد'),
      v_user,'Return transfer after cruise; suggested only'
    ) returning id into v_return_id;
    v_return_ids := array_append(v_return_ids,v_return_id);
  end loop;

  return jsonb_build_object('outbound_plan_ids',to_jsonb(v_outbound_ids),'return_plan_ids',to_jsonb(v_return_ids));
end;
$$;
revoke all on function public.create_multi_vehicle_round_trip_dispatch_suggestions(uuid,jsonb) from public;
grant execute on function public.create_multi_vehicle_round_trip_dispatch_suggestions(uuid,jsonb) to authenticated;
