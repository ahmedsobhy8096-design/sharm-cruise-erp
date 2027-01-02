do $migration$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.create_dispatch_route_suggestion(uuid,uuid,uuid[],jsonb,integer,integer,integer,integer,text)'::regprocedure);

  v_def := replace(v_def,
    'select coalesce(sum(b.adults+b.children+b.infants),0)::integer into v_actual_total',
    'select coalesce(sum(b.adults+b.children+b.infants+coalesce(b.complimentary_count,0)),0)::integer into v_actual_total');

  v_def := replace(v_def,
    'v_pax := v_booking.adults+v_booking.children+v_booking.infants;',
    'v_pax := v_booking.adults+v_booking.children+v_booking.infants+coalesce(v_booking.complimentary_count,0);');

  v_def := replace(v_def,
    '  insert into public.dispatch_route_plans(',
    '  update public.dispatch_route_plans set status=''cancelled'',updated_at=now() where trip_id=p_trip_id and vehicle_id=p_vehicle_id and leg=''outbound'' and status=''suggested'';' || chr(10) ||
    '  insert into public.dispatch_route_plans(');

  v_def := replace(v_def,
    'where trip_id=p_trip_id and booking_id=v_booking.id' || chr(10) ||
    '    order by created_at desc limit 1 for update;',
    'where trip_id=p_trip_id and booking_id=v_booking.id and direction in (''outbound'',''round_trip'')' || chr(10) ||
    '      and status=''planned'' and route_plan_id is null' || chr(10) ||
    '    order by created_at desc limit 1 for update;');

  if position('coalesce(b.complimentary_count,0)' in v_def)=0
     or position('route_plan_id is null' in v_def)=0
     or position('set status=''cancelled''' in v_def)=0 then
    raise exception 'Single vehicle dispatch hardening replacements did not all apply';
  end if;
  execute v_def;
end;
$migration$;
