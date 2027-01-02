do $$
declare v_name text; v_def text;
begin
 foreach v_name in array array['create_reception_dispatch_round_trip','approve_reception_aware_dispatch_route_plan'] loop
  select pg_get_functiondef(p.oid) into v_def from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname=v_name;
  if v_def is null then raise exception 'Missing required RPC: %',v_name; end if;
  if position('h.latitude not between -90 and 90' in v_def)=0 then
   if position('h.latitude is null or h.longitude is null' in v_def)=0 then raise exception 'Hotel coordinate guard anchor missing in %',v_name; end if;
   v_def:=replace(v_def,'h.latitude is null or h.longitude is null','h.latitude is null or h.longitude is null or h.latitude not between -90 and 90 or h.longitude not between -180 and 180');
  end if;
  if position('r.latitude not between -90 and 90' in v_def)=0 then
   if position('r.latitude is null or r.longitude is null' in v_def)=0 then raise exception 'Reception coordinate guard anchor missing in %',v_name; end if;
   v_def:=replace(v_def,'r.latitude is null or r.longitude is null','r.latitude is null or r.longitude is null or r.latitude not between -90 and 90 or r.longitude not between -180 and 180');
  end if;
  execute v_def;
 end loop;
end $$;
