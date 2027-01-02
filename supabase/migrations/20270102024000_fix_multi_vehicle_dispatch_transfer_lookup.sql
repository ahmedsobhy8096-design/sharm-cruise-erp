do $$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.create_multi_vehicle_dispatch_suggestions(uuid,jsonb)'::regprocedure);
  if position('order by t.created_at desc limit 1 for update' in v_def)=0 then
    raise exception 'Expected transfer lookup was not found; refusing to patch an unexpected function definition';
  end if;
  v_def := replace(v_def,
    'where t.trip_id=p_trip_id and t.booking_id=v_booking.id order by t.created_at desc limit 1 for update',
    'where t.trip_id=p_trip_id and t.booking_id=v_booking.id and t.status=''planned'' and t.route_plan_id is null and t.direction in (''outbound'',''round_trip'') order by t.id desc limit 1 for update');
  execute v_def;
end $$;
