do $$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.approve_dispatch_route_plan(uuid)'::regprocedure);
  if position('and leg=''return''' in v_def)=0 then
    raise exception 'Expected return-plan lookup was not found; refusing to patch an unexpected function definition';
  end if;
  if position('and leg=''return'' and status=''suggested''' in v_def)>0 then
    raise notice 'Return-plan lookup already filters suggested plans';
    return;
  end if;
  v_def := replace(v_def,
    'where trip_id=v_plan.trip_id and vehicle_id=v_plan.vehicle_id and leg=''return''',
    'where trip_id=v_plan.trip_id and vehicle_id=v_plan.vehicle_id and leg=''return'' and status=''suggested''');
  execute v_def;
end $$;
