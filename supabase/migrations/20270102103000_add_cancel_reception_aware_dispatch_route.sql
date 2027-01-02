create or replace function public.cancel_reception_aware_dispatch_route_plan(p_plan_id uuid)
returns jsonb
language plpgsql
security definer
set search_path=public,auth
as $$
declare
 v_user uuid:=auth.uid();
 v_role text;
 v_plan public.dispatch_route_plans%rowtype;
 v_return public.dispatch_route_plans%rowtype;
 v_bookings uuid[];
 v_return_bookings uuid[];
 v_matches integer;
 v_cancelled integer;
begin
 if v_user is null then raise exception 'يلزم تسجيل الدخول'; end if;
 select role into v_role from public.user_profiles where user_id=v_user and is_active=true;
 if v_role not in ('manager','operations') then raise exception 'إلغاء مقترحات التوزيع متاح للمدير والتشغيل فقط'; end if;
 select * into v_plan from public.dispatch_route_plans where id=p_plan_id for update;
 if not found or v_plan.leg<>'outbound' or v_plan.status<>'suggested' or v_plan.algorithm_version<>'osrm-reception-mixed-v1' then
  raise exception 'مقترح الذهاب غير موجود أو لم يعد قابلًا للإلغاء';
 end if;
 select array_agg(t.booking_id order by t.booking_id) into v_bookings
 from public.transfers t where t.route_plan_id=v_plan.id and t.direction='outbound' and t.status='planned';
 if coalesce(cardinality(v_bookings),0)=0 then raise exception 'لا توجد تكليفات معلقة مرتبطة بالمقترح'; end if;
 select count(*) into v_matches
 from public.dispatch_route_plans p
 where p.trip_id=v_plan.trip_id and p.vehicle_id=v_plan.vehicle_id and p.leg='return'
  and p.status='suggested' and p.algorithm_version='osrm-reception-mixed-v1'
  and (select array_agg(t.booking_id order by t.booking_id) from public.transfers t
       where t.route_plan_id=p.id and t.direction='return' and t.status='planned')=v_bookings;
 if v_matches<>1 then raise exception 'تعذر تحديد مقترح العودة المطابق بصورة فريدة؛ راجع المقترحات المكررة'; end if;
 select * into v_return from public.dispatch_route_plans p
 where p.trip_id=v_plan.trip_id and p.vehicle_id=v_plan.vehicle_id and p.leg='return'
  and p.status='suggested' and p.algorithm_version='osrm-reception-mixed-v1'
  and (select array_agg(t.booking_id order by t.booking_id) from public.transfers t
       where t.route_plan_id=p.id and t.direction='return' and t.status='planned')=v_bookings
 for update;
 select array_agg(t.booking_id order by t.booking_id) into v_return_bookings
 from public.transfers t where t.route_plan_id=v_return.id and t.direction='return' and t.status='planned';
 if v_return_bookings is distinct from v_bookings then raise exception 'قائمة حجوزات الذهاب والعودة غير متطابقة'; end if;
 if exists(select 1 from public.transfers where route_plan_id in(v_plan.id,v_return.id) and status<>'planned') then
  raise exception 'لا يمكن إلغاء مسار بدأ تنفيذه أو تم إسناده';
 end if;
 update public.transfers set status='cancelled',
  notes=concat_ws(E'\n',nullif(notes,''),'Reception-aware route suggestion cancelled by manager/operations')
 where route_plan_id in(v_plan.id,v_return.id) and status='planned';
 get diagnostics v_cancelled=row_count;
 update public.dispatch_route_plans set status='cancelled',updated_at=now(),
  notes=concat_ws(E'\n',nullif(notes,''),'Cancelled together with matching round-trip suggestion')
 where id in(v_plan.id,v_return.id) and status='suggested';
 insert into public.audit_log(table_name,record_id,action,old_data,new_data,changed_by)
 values('dispatch_route_plans',v_plan.id,'cancel_reception_aware_round_trip',
  jsonb_build_object('outbound_status','suggested','return_status','suggested'),
  jsonb_build_object('outbound_status','cancelled','return_status','cancelled','return_plan_id',v_return.id,'cancelled_transfers',v_cancelled,'booking_ids',to_jsonb(v_bookings)),v_user);
 return jsonb_build_object('outbound_plan_id',v_plan.id,'return_plan_id',v_return.id,'cancelled_transfers',v_cancelled);
end;
$$;
revoke all on function public.cancel_reception_aware_dispatch_route_plan(uuid) from public,anon;
grant execute on function public.cancel_reception_aware_dispatch_route_plan(uuid) to authenticated;
