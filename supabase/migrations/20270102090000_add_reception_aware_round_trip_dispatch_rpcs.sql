alter table public.dispatch_route_plans add column if not exists ordered_stop_keys text[] not null default '{}';
comment on column public.dispatch_route_plans.ordered_stop_keys is 'Authoritative mixed stop order: h:<hotel uuid> or r:<reception uuid>.';

create or replace function public.create_reception_aware_multi_vehicle_round_trip_dispatch_suggestions(p_trip_id uuid,p_routes jsonb)
returns jsonb language plpgsql security definer set search_path=public,auth as $$
declare
 v_user uuid:=auth.uid(); v_role text; v_route jsonb; v_vehicle public.vehicles%rowtype; v_booking public.bookings%rowtype;
 v_booking_ids uuid[]; v_stop_keys text[]; v_return_keys text[]; v_hotel_ids uuid[]; v_reception_ids uuid[];
 v_plan_id uuid; v_return_id uuid; v_outbound_ids uuid[]:='{}'; v_return_ids uuid[]:='{}'; v_pax integer; v_existing_pax integer;
 v_key text; v_expected_keys text[]; v_sequence integer;
begin
 if v_user is null then raise exception 'يلزم تسجيل الدخول'; end if;
 select role into v_role from public.user_profiles where user_id=v_user and is_active=true;
 if v_role not in ('manager','operations') then raise exception 'ليس لديك صلاحية حفظ مقترحات التوزيع'; end if;
 if jsonb_typeof(p_routes)<>'array' or jsonb_array_length(p_routes)<1 or jsonb_array_length(p_routes)>20 then raise exception 'قائمة مسارات السيارات غير صحيحة'; end if;
 perform 1 from public.trips where id=p_trip_id for update; if not found then raise exception 'الرحلة غير موجودة'; end if;
 for v_route in select value from jsonb_array_elements(p_routes) loop
  v_booking_ids:=array(select jsonb_array_elements_text(v_route->'booking_ids')::uuid);
  v_stop_keys:=array(select jsonb_array_elements_text(v_route->'outbound_stop_keys'));
  v_return_keys:=array(select jsonb_array_elements_text(v_route->'return_stop_keys'));
  if cardinality(v_booking_ids)<1 or cardinality(v_booking_ids)<>(select count(distinct x) from unnest(v_booking_ids) x) then raise exception 'الحجوزات داخل السيارة فارغة أو مكررة'; end if;
  if cardinality(v_stop_keys)<1 or cardinality(v_stop_keys)<>(select count(distinct x) from unnest(v_stop_keys) x) then raise exception 'محطات الذهاب فارغة أو مكررة'; end if;
  if v_return_keys<>array(select x from unnest(v_stop_keys) with ordinality q(x,n) order by n desc) then raise exception 'ترتيب العودة يجب أن يعكس محطات الذهاب'; end if;
  select * into v_vehicle from public.vehicles where id=(v_route->>'vehicle_id')::uuid and is_active=true for share;
  if not found or v_vehicle.capacity<1 or v_vehicle.capacity<>(v_route->>'capacity_snapshot')::integer then raise exception 'السيارة غير نشطة أو تغيرت سعتها؛ أعد حساب التوزيع'; end if;
  if jsonb_typeof(v_route->'outbound_geometry')<>'object' or jsonb_typeof(v_route->'return_geometry')<>'object'
   or coalesce((v_route->>'outbound_distance_m')::integer,-1)<0 or coalesce((v_route->>'outbound_duration_s')::integer,-1)<0
   or coalesce((v_route->>'return_distance_m')::integer,-1)<0 or coalesce((v_route->>'return_duration_s')::integer,-1)<0 then raise exception 'بيانات هندسة أو مسافة أو زمن المسار غير صحيحة'; end if;
  if exists(select 1 from unnest(v_booking_ids) u(id)
   left join public.bookings b on b.id=u.id left join public.hotels h on h.id=b.hotel_id left join public.hotel_receptions r on r.id=b.reception_id
   where b.id is null or b.trip_id<>p_trip_id or b.status<>'confirmed' or h.id is null
    or (b.reception_id is null and (h.geocode_status<>'verified' or h.latitude is null or h.longitude is null))
    or (b.reception_id is not null and (r.id is null or not r.is_active or r.hotel_id<>b.hotel_id or r.geocode_status<>'verified' or r.latitude is null or r.longitude is null)))
   then raise exception 'يوجد حجز غير مؤكد أو محطة استقبال/فندق بلا إحداثيات معتمدة أو حجز لا يخص الرحلة'; end if;
  select coalesce(sum(b.adults+b.children+b.infants+coalesce(b.complimentary_count,0)),0)::integer,
   array_agg(distinct case when b.reception_id is not null then 'r:'||b.reception_id::text else 'h:'||b.hotel_id::text end)
   into v_pax,v_expected_keys from public.bookings b where b.id=any(v_booking_ids);
  if v_pax<>(v_route->>'passenger_total')::integer or v_pax>v_vehicle.capacity then raise exception 'عدد الركاب تغير أو يتجاوز سعة السيارة'; end if;
  if cardinality(v_stop_keys)<>cardinality(v_expected_keys) or not(v_stop_keys@>v_expected_keys and v_expected_keys@>v_stop_keys) then raise exception 'محطات المسار لا تطابق نقاط الاستقبال/الفنادق الخاصة بالحجوزات'; end if;
  select coalesce(sum(t.passenger_count),0)::integer into v_existing_pax from public.transfers t
   where t.trip_id=p_trip_id and t.vehicle_id=v_vehicle.id and t.status in ('assigned','picked_up','completed')
    and t.direction in ('outbound','round_trip') and not(t.booking_id=any(v_booking_ids));
  if v_existing_pax+v_pax>v_vehicle.capacity then raise exception 'السعة المتبقية للسيارة لا تكفي'; end if;
  if exists(select 1 from public.transfers t where t.trip_id=p_trip_id and t.booking_id=any(v_booking_ids) and t.status not in ('planned','cancelled')) then raise exception 'يوجد حجز له ترانسفير بدأ تنفيذه أو اكتمل'; end if;
 end loop;
 for v_route in select value from jsonb_array_elements(p_routes) loop
  v_booking_ids:=array(select jsonb_array_elements_text(v_route->'booking_ids')::uuid);
  v_stop_keys:=array(select jsonb_array_elements_text(v_route->'outbound_stop_keys'));
  v_return_keys:=array(select jsonb_array_elements_text(v_route->'return_stop_keys'));
  select * into v_vehicle from public.vehicles where id=(v_route->>'vehicle_id')::uuid;
  select coalesce(sum(b.adults+b.children+b.infants+coalesce(b.complimentary_count,0)),0)::integer,
   array_agg(distinct b.hotel_id),array_agg(distinct b.reception_id) filter(where b.reception_id is not null)
   into v_pax,v_hotel_ids,v_reception_ids from public.bookings b where b.id=any(v_booking_ids);
  update public.dispatch_route_plans set status='cancelled',updated_at=now()
   where trip_id=p_trip_id and vehicle_id=v_vehicle.id and status='suggested' and leg in ('outbound','return');
  insert into public.dispatch_route_plans(trip_id,vehicle_id,leg,status,algorithm_version,route_provider,ordered_stop_ids,ordered_stop_reception_ids,ordered_stop_keys,route_geometry,total_distance_m,estimated_duration_s,passenger_total,capacity_snapshot,warnings,created_by,notes)
  values(p_trip_id,v_vehicle.id,'outbound','suggested','osrm-reception-mixed-v1','osrm',coalesce(v_hotel_ids,'{}'),coalesce(v_reception_ids,'{}'),v_stop_keys,v_route->'outbound_geometry',(v_route->>'outbound_distance_m')::integer,(v_route->>'outbound_duration_s')::integer,v_pax,v_vehicle.capacity,jsonb_build_array('محطات مختلطة: مدخل الفندق أو نقطة الاستقبال المعتمدة؛ يحتاج مراجعة بشرية'),v_user,'Reception-aware outbound suggestion; not approved') returning id into v_plan_id;
  v_outbound_ids:=array_append(v_outbound_ids,v_plan_id);
  insert into public.dispatch_route_plans(trip_id,vehicle_id,leg,status,algorithm_version,route_provider,ordered_stop_ids,ordered_stop_reception_ids,ordered_stop_keys,route_geometry,total_distance_m,estimated_duration_s,passenger_total,capacity_snapshot,warnings,created_by,notes)
  values(p_trip_id,v_vehicle.id,'return','suggested','osrm-reception-mixed-v1','osrm',coalesce(v_hotel_ids,'{}'),coalesce(v_reception_ids,'{}'),v_return_keys,v_route->'return_geometry',(v_route->>'return_distance_m')::integer,(v_route->>'return_duration_s')::integer,v_pax,v_vehicle.capacity,jsonb_build_array('عودة إلى نفس نقاط استقبال/فنادق ركاب السيارة؛ يحتاج مراجعة بشرية'),v_user,'Reception-aware return suggestion; not approved') returning id into v_return_id;
  v_return_ids:=array_append(v_return_ids,v_return_id);
  for v_booking in select b.* from unnest(v_booking_ids) with ordinality u(id,n) join public.bookings b on b.id=u.id order by u.n loop
   v_key:=case when v_booking.reception_id is not null then 'r:'||v_booking.reception_id::text else 'h:'||v_booking.hotel_id::text end;
   v_sequence:=array_position(v_stop_keys,v_key);
   update public.transfers set status='cancelled',notes=concat_ws(E'\n',nullif(notes,''),'Superseded by reception-aware route')
    where trip_id=p_trip_id and booking_id=v_booking.id and status='planned' and route_plan_id is null and direction in ('outbound','round_trip');
   insert into public.transfers(trip_id,booking_id,vehicle_id,pickup_hotel_id,reception_id,pickup_time,passenger_count,direction,status,route_plan_id,route_sequence,notes)
   values(p_trip_id,v_booking.id,v_vehicle.id,v_booking.hotel_id,v_booking.reception_id,v_booking.pickup_time,v_booking.adults+v_booking.children+v_booking.infants+coalesce(v_booking.complimentary_count,0),'outbound','planned',v_plan_id,v_sequence,'Suggested reception-aware outbound route; not approved');
   v_sequence:=array_position(v_return_keys,v_key);
   insert into public.transfers(trip_id,booking_id,vehicle_id,pickup_hotel_id,reception_id,pickup_time,passenger_count,direction,status,route_plan_id,route_sequence,notes)
   values(p_trip_id,v_booking.id,v_vehicle.id,v_booking.hotel_id,v_booking.reception_id,null,v_booking.adults+v_booking.children+v_booking.infants+coalesce(v_booking.complimentary_count,0),'return','planned',v_return_id,v_sequence,'Suggested reception-aware return route; not approved');
  end loop;
 end loop;
 return jsonb_build_object('outbound_plan_ids',to_jsonb(v_outbound_ids),'return_plan_ids',to_jsonb(v_return_ids));
end; $$;

create or replace function public.approve_reception_aware_dispatch_route_plan(p_plan_id uuid)
returns jsonb language plpgsql security definer set search_path=public,auth as $$
declare
 v_user uuid:=auth.uid(); v_role text; v_plan public.dispatch_route_plans%rowtype; v_return public.dispatch_route_plans%rowtype;
 v_vehicle public.vehicles%rowtype; v_count integer; v_pax integer; v_return_count integer; v_return_pax integer;
 v_bookings uuid[]; v_return_bookings uuid[]; v_expected_keys text[]; v_expected_receptions uuid[]; v_other_pax integer;
begin
 if v_user is null then raise exception 'يلزم تسجيل الدخول'; end if;
 select role into v_role from public.user_profiles where user_id=v_user and is_active=true;
 if v_role not in ('manager','operations') then raise exception 'اعتماد المسارات متاح للمدير والتشغيل فقط'; end if;
 select * into v_plan from public.dispatch_route_plans where id=p_plan_id for update;
 if not found or v_plan.leg<>'outbound' or v_plan.status<>'suggested' or v_plan.algorithm_version<>'osrm-reception-mixed-v1' then raise exception 'مقترح الذهاب غير موجود أو ليس في حالة انتظار'; end if;
 select * into v_return from public.dispatch_route_plans where trip_id=v_plan.trip_id and vehicle_id=v_plan.vehicle_id and leg='return' and status='suggested' and algorithm_version='osrm-reception-mixed-v1' order by created_at desc limit 1 for update;
 if not found or v_return.passenger_total<>v_plan.passenger_total or v_return.capacity_snapshot<>v_plan.capacity_snapshot then raise exception 'مقترح العودة غير موجود أو غير مطابق'; end if;
 select * into v_vehicle from public.vehicles where id=v_plan.vehicle_id and is_active=true for share;
 if not found or v_vehicle.capacity<1 or v_vehicle.capacity<>v_plan.capacity_snapshot then raise exception 'السيارة غير نشطة أو تغيرت سعتها'; end if;
 select count(*),coalesce(sum(t.passenger_count),0)::integer,array_agg(t.booking_id order by t.booking_id) into v_count,v_pax,v_bookings from public.transfers t where t.route_plan_id=v_plan.id and t.status='planned' and t.direction='outbound';
 select count(*),coalesce(sum(t.passenger_count),0)::integer,array_agg(t.booking_id order by t.booking_id) into v_return_count,v_return_pax,v_return_bookings from public.transfers t where t.route_plan_id=v_return.id and t.status='planned' and t.direction='return';
 if v_count<1 or v_count<>v_return_count or v_pax<>v_plan.passenger_total or v_return_pax<>v_pax or v_bookings<>v_return_bookings then raise exception 'تكليفات الذهاب والعودة تغيرت أو لا تطابق نفس الحجوزات'; end if;
 if v_pax>v_vehicle.capacity then raise exception 'عدد الركاب يتجاوز سعة السيارة'; end if;
 if exists(select 1 from public.transfers t join public.bookings b on b.id=t.booking_id left join public.hotels h on h.id=b.hotel_id left join public.hotel_receptions r on r.id=b.reception_id
  where t.route_plan_id in(v_plan.id,v_return.id) and (b.status<>'confirmed' or b.trip_id<>v_plan.trip_id or t.pickup_hotel_id<>b.hotel_id or t.reception_id is distinct from b.reception_id
   or t.passenger_count<>(b.adults+b.children+b.infants+coalesce(b.complimentary_count,0)) or (t.direction='outbound' and t.pickup_time is distinct from b.pickup_time)
   or (b.reception_id is null and (h.id is null or h.geocode_status<>'verified' or h.latitude is null or h.longitude is null))
   or (b.reception_id is not null and (r.id is null or not r.is_active or r.hotel_id<>b.hotel_id or r.geocode_status<>'verified' or r.latitude is null or r.longitude is null))))
  then raise exception 'تغير الحجز أو موقع الفندق/الاستقبال؛ لا يمكن اعتماد المسار'; end if;
 select array_agg(distinct case when b.reception_id is not null then 'r:'||b.reception_id::text else 'h:'||b.hotel_id::text end),
  array_agg(distinct b.reception_id) filter(where b.reception_id is not null)
 into v_expected_keys,v_expected_receptions from public.transfers t join public.bookings b on b.id=t.booking_id where t.route_plan_id=v_plan.id and t.direction='outbound';
 if cardinality(v_expected_keys)<>cardinality(v_plan.ordered_stop_keys) or not(v_expected_keys@>v_plan.ordered_stop_keys and v_plan.ordered_stop_keys@>v_expected_keys) then raise exception 'محطات الذهاب لا تطابق حجوزات السيارة'; end if;
 if v_return.ordered_stop_keys<>array(select x from unnest(v_plan.ordered_stop_keys) with ordinality q(x,n) order by n desc) then raise exception 'ترتيب العودة لا يعكس ترتيب الذهاب'; end if;
 if cardinality(coalesce(v_expected_receptions,'{}'))<>cardinality(v_plan.ordered_stop_reception_ids) or not(coalesce(v_expected_receptions,'{}')@>v_plan.ordered_stop_reception_ids and v_plan.ordered_stop_reception_ids@>coalesce(v_expected_receptions,'{}')) then raise exception 'قائمة الاستقبالات لا تطابق الحجوزات'; end if;
 if exists(select 1 from public.transfers t join public.bookings b on b.id=t.booking_id where t.route_plan_id=v_plan.id and t.route_sequence<>array_position(v_plan.ordered_stop_keys,case when b.reception_id is not null then 'r:'||b.reception_id::text else 'h:'||b.hotel_id::text end))
  or exists(select 1 from public.transfers t join public.bookings b on b.id=t.booking_id where t.route_plan_id=v_return.id and t.route_sequence<>array_position(v_return.ordered_stop_keys,case when b.reception_id is not null then 'r:'||b.reception_id::text else 'h:'||b.hotel_id::text end)) then raise exception 'ترتيب تكليفات الذهاب أو العودة غير مطابق'; end if;
 select coalesce(sum(t.passenger_count),0)::integer into v_other_pax from public.transfers t where t.trip_id=v_plan.trip_id and t.vehicle_id=v_plan.vehicle_id and t.status in('assigned','picked_up','completed') and t.direction in('outbound','round_trip') and t.route_plan_id is distinct from v_plan.id;
 if v_other_pax+v_pax>v_vehicle.capacity then raise exception 'الاعتمادات الحالية تتجاوز سعة السيارة'; end if;
 if exists(select 1 from public.transfers t join public.transfers current_route on current_route.route_plan_id=v_plan.id and current_route.booking_id=t.booking_id where t.trip_id=v_plan.trip_id and t.id<>current_route.id and t.route_plan_id not in(v_plan.id,v_return.id) and t.status in('assigned','picked_up','completed')) then raise exception 'أحد الحجوزات له تكليف آخر نشط'; end if;
 update public.dispatch_route_plans set status='approved',approved_by=v_user,approved_at=now(),updated_at=now() where id in(v_plan.id,v_return.id);
 update public.transfers set status='assigned',notes=concat_ws(E'\n',nullif(notes,''),'Route approved by operations') where route_plan_id=v_plan.id and status='planned';
 update public.transfers set status='assigned',notes=concat_ws(E'\n',nullif(notes,''),'Return route approved by operations') where route_plan_id=v_return.id and status='planned';
 insert into public.audit_log(table_name,record_id,action,old_data,new_data,changed_by) values('dispatch_route_plans',v_plan.id,'approve_reception_aware_round_trip',jsonb_build_object('outbound_status','suggested','return_status','suggested'),jsonb_build_object('outbound_status','approved','return_status','approved','vehicle_id',v_plan.vehicle_id,'trip_id',v_plan.trip_id,'passenger_total',v_pax,'assigned_bookings',v_count,'return_plan_id',v_return.id,'ordered_stop_keys',to_jsonb(v_plan.ordered_stop_keys)),v_user);
 return jsonb_build_object('outbound_plan_id',v_plan.id,'return_plan_id',v_return.id,'assigned_bookings',v_count,'passenger_total',v_pax,'vehicle_id',v_vehicle.id);
end; $$;

revoke all on function public.create_reception_aware_multi_vehicle_round_trip_dispatch_suggestions(uuid,jsonb) from public,anon;
grant execute on function public.create_reception_aware_multi_vehicle_round_trip_dispatch_suggestions(uuid,jsonb) to authenticated;
revoke all on function public.approve_reception_aware_dispatch_route_plan(uuid) from public,anon;
grant execute on function public.approve_reception_aware_dispatch_route_plan(uuid) to authenticated;
