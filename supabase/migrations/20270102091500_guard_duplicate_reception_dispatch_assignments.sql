do $$
declare
 v_def text;
 v_anchor text := 'perform 1 from public.trips where id=p_trip_id for update;';
 v_guard text := $guard$if exists(select 1 from jsonb_array_elements(p_routes) r cross join lateral jsonb_array_elements_text(r.value->'booking_ids') b(id) group by b.id having count(*)>1) then raise exception 'لا يمكن توزيع الحجز على أكثر من سيارة'; end if;
 if exists(select 1 from jsonb_array_elements(p_routes) r group by r.value->>'vehicle_id' having count(*)>1) then raise exception 'السيارة مكررة في المقترح'; end if;$guard$;
begin
 select pg_get_functiondef('public.create_reception_aware_multi_vehicle_round_trip_dispatch_suggestions(uuid,jsonb)'::regprocedure) into v_def;
 if position(v_guard in v_def)>0 then return; end if;
 if position(v_anchor in v_def)=0 then raise exception 'Could not locate safe insertion point in dispatch RPC'; end if;
 v_def:=replace(v_def,v_anchor,v_guard||E'\n  '||v_anchor);
 execute v_def;
end $$;
