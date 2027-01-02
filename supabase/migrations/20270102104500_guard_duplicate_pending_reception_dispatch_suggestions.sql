do $$
declare
 v_def text;
 v_anchor text := $anchor$if exists(select 1 from public.transfers t where t.trip_id=p_trip_id and t.booking_id=any(v_booking_ids)
      and t.status not in ('planned','cancelled')) then raise exception 'يوجد حجز له ترانسفير بدأ تنفيذه أو اكتمل'; end if;$anchor$;
 v_extra text := $extra$if exists(
      select 1 from public.transfers t join public.dispatch_route_plans p on p.id=t.route_plan_id
      where t.trip_id=p_trip_id and t.booking_id=any(v_booking_ids) and t.status='planned'
       and p.status='suggested' and p.algorithm_version='osrm-reception-mixed-v1'
    ) then raise exception 'الحجز موجود بالفعل في مقترح توزيع معلق؛ ألغِ المقترح السابق أولًا'; end if;$extra$;
begin
 select pg_get_functiondef('public.create_reception_dispatch_round_trip(uuid,jsonb)'::regprocedure) into v_def;
 if position('الحجز موجود بالفعل في مقترح توزيع معلق' in v_def)=0 then
  if position(v_anchor in v_def)=0 then raise exception 'Pending suggestion guard anchor missing'; end if;
  v_def:=replace(v_def,v_anchor,v_anchor||E'\n    '||v_extra);
  execute v_def;
 end if;
end $$;
