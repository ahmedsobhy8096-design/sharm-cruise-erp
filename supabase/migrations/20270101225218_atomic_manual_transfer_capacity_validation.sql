-- Create manual transfer assignments atomically and enforce vehicle capacity under a row lock.
create or replace function public.create_manual_transfer_atomic(
  p_trip_id uuid,
  p_vehicle_id uuid,
  p_hotel_id uuid,
  p_passenger_count integer,
  p_direction text,
  p_pickup_time time without time zone default null,
  p_notes text default null
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_capacity integer;
  v_assigned integer;
  v_transfer_id uuid;
begin
  if auth.uid() is null or public.current_staff_role() not in ('manager','operations') then
    raise exception 'تسجيل مشوار الترانسفير متاح للمدير والتشغيل فقط' using errcode='42501';
  end if;
  if p_passenger_count is null or p_passenger_count<1 then raise exception 'عدد الركاب لازم يكون أكبر من صفر'; end if;
  if p_direction not in ('outbound','return','round_trip') then raise exception 'نوع المشوار غير صحيح'; end if;
  perform 1 from public.trips where id=p_trip_id for update;
  if not found then raise exception 'الرحلة غير موجودة'; end if;
  select capacity into v_capacity from public.vehicles where id=p_vehicle_id and is_active=true for update;
  if not found then raise exception 'العربية غير موجودة أو متوقفة'; end if;
  if v_capacity is null or v_capacity<1 then raise exception 'سعة العربية غير مسجلة'; end if;
  if p_hotel_id is not null and not exists(select 1 from public.hotels where id=p_hotel_id and is_active=true) then
    raise exception 'الفندق غير موجود أو غير مفعل';
  end if;
  select coalesce(sum(passenger_count),0) into v_assigned
    from public.transfers
   where trip_id=p_trip_id and vehicle_id=p_vehicle_id and status not in ('cancelled','rejected');
  if v_assigned+p_passenger_count>v_capacity then
    raise exception 'تجاوز سعة العربية: المسند حالياً % من %، والطلب الجديد %',v_assigned,v_capacity,p_passenger_count;
  end if;
  insert into public.transfers(trip_id,vehicle_id,pickup_hotel_id,pickup_time,passenger_count,direction,status,notes)
  values(p_trip_id,p_vehicle_id,p_hotel_id,p_pickup_time,p_passenger_count,p_direction,'assigned',p_notes)
  returning id into v_transfer_id;
  return v_transfer_id;
end;
$function$;
revoke all on function public.create_manual_transfer_atomic(uuid,uuid,uuid,integer,text,time,text) from public;
revoke all on function public.create_manual_transfer_atomic(uuid,uuid,uuid,integer,text,time,text) from anon;
grant execute on function public.create_manual_transfer_atomic(uuid,uuid,uuid,integer,text,time,text) to authenticated;
