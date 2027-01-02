create or replace function public.validate_hotel_reception_integrity()
returns trigger
language plpgsql
security definer
set search_path=public
as $$
begin
 if not exists(
  select 1 from public.hotel_group_members m
  where m.group_id=new.group_id and m.hotel_id=new.hotel_id
 ) then
  raise exception 'الفندق لازم يكون عضوًا في مجموعة الاستقبال المختارة';
 end if;
 if new.geocode_status='verified' then
  if new.latitude is null or new.longitude is null then
   raise exception 'لا يمكن اعتماد نقطة استقبال بدون إحداثيات كاملة';
  end if;
  if nullif(btrim(coalesce(new.geocode_source,'')),'') is null then
   raise exception 'مصدر الإحداثيات مطلوب لاعتماد نقطة الاستقبال';
  end if;
 end if;
 if tg_op='UPDATE' and (new.hotel_id is distinct from old.hotel_id or new.group_id is distinct from old.group_id) then
  if exists(select 1 from public.bookings b where b.reception_id=old.id)
     or exists(select 1 from public.transfers t where t.reception_id=old.id) then
   raise exception 'لا يمكن نقل نقطة استقبال مرتبطة بحجوزات أو ترانسفيرات سابقة';
  end if;
 end if;
 new.updated_at:=now();
 return new;
end;
$$;
drop trigger if exists validate_hotel_reception_integrity on public.hotel_receptions;
create trigger validate_hotel_reception_integrity
before insert or update on public.hotel_receptions
for each row execute function public.validate_hotel_reception_integrity();

create or replace function public.prevent_removing_reception_group_member()
returns trigger
language plpgsql
security definer
set search_path=public
as $$
begin
 if exists(select 1 from public.hotel_receptions r where r.group_id=old.group_id and r.hotel_id=old.hotel_id) then
  raise exception 'لا يمكن حذف الفندق من المجموعة قبل نقل أو إيقاف نقاط الاستقبال المرتبطة به';
 end if;
 return old;
end;
$$;
drop trigger if exists prevent_removing_reception_group_member on public.hotel_group_members;
create trigger prevent_removing_reception_group_member
before delete on public.hotel_group_members
for each row execute function public.prevent_removing_reception_group_member();
