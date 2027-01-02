create or replace function public.create_office_invoice_atomic(
 p_office_id uuid,p_currency text,p_notes text default null
) returns table(invoice_id uuid,invoice_no bigint,item_count integer,total_amount numeric)
language plpgsql security definer set search_path=public,pg_temp
as $$
declare
 v_invoice_id uuid; v_invoice_no bigint; v_item_count integer:=0; v_total numeric(14,2):=0; v_booking record;
begin
 if auth.uid() is null then raise exception 'يلزم تسجيل الدخول' using errcode='42501'; end if;
 if public.current_staff_role() not in ('manager','accounts') then raise exception 'إنشاء الفواتير متاح للمدير والحسابات فقط' using errcode='42501'; end if;
 if p_office_id is null then raise exception 'اختر المكتب'; end if;
 if p_currency not in ('EGP','EUR','USD','GBP','JOD') then raise exception 'عملة الفاتورة غير صحيحة'; end if;
 perform pg_advisory_xact_lock(hashtextextended('sharm-cruise-invoice-number',0));
 perform 1 from public.offices where id=p_office_id for share;
 if not found then raise exception 'المكتب غير موجود'; end if;
 perform b.id from public.bookings b
 where b.office_id=p_office_id and b.currency=p_currency and b.status='confirmed'
 and not exists(select 1 from public.invoice_items ii where ii.booking_id=b.id)
 order by b.id for update;
 select count(*) into v_item_count from public.bookings b
 where b.office_id=p_office_id and b.currency=p_currency and b.status='confirmed'
 and not exists(select 1 from public.invoice_items ii where ii.booking_id=b.id);
 if v_item_count=0 then raise exception 'لا توجد حجوزات مؤكدة غير مفوترة لهذا المكتب والعملة'; end if;
 if exists(select 1 from public.bookings b where b.office_id=p_office_id and b.currency=p_currency
 and b.status='confirmed' and not exists(select 1 from public.invoice_items ii where ii.booking_id=b.id)
 and b.unit_price<=0) then raise exception 'يوجد حجز مؤكد بدون سعر وحدة؛ أكمل التسعير قبل إصدار الفاتورة'; end if;
 v_invoice_no:=coalesce((select max(i.invoice_no) from public.invoices i),0)+1;
 insert into public.invoices(invoice_no,office_id,currency,invoice_date,status,notes)
 values(v_invoice_no,p_office_id,p_currency,current_date,'open',nullif(trim(p_notes),''))
 returning id into v_invoice_id;
 for v_booking in
  select b.id,b.booking_no,(b.adults+b.children+b.infants)::numeric as qty,
   (b.unit_price+b.photo_juice_fee)::numeric(14,2) as price
  from public.bookings b where b.office_id=p_office_id and b.currency=p_currency and b.status='confirmed'
  and not exists(select 1 from public.invoice_items ii where ii.booking_id=b.id)
  order by b.booking_no
 loop
  insert into public.invoice_items(invoice_id,booking_id,description,quantity,unit_price)
  values(v_invoice_id,v_booking.id,'حجز SC-'||v_booking.booking_no||' (يشمل التذكرة والتصوير والعصير)',v_booking.qty,v_booking.price);
 end loop;
 select coalesce(sum(ii.amount),0)::numeric(14,2) into v_total from public.invoice_items ii where ii.invoice_id=v_invoice_id;
 if v_total<=0 then raise exception 'إجمالي الفاتورة غير صالح'; end if;
 return query select v_invoice_id,v_invoice_no,v_item_count,v_total;
end; $$;
revoke all on function public.create_office_invoice_atomic(uuid,text,text) from public,anon;
grant execute on function public.create_office_invoice_atomic(uuid,text,text) to authenticated;

create or replace view public.unbilled_booking_pricing_queue
with (security_invoker=true)
as
select b.id as booking_id,b.booking_no,b.office_id,o.name as office_name,b.trip_id,t.trip_date,bt.name as boat_name,
 b.currency,b.adults,b.children,b.infants,b.complimentary_count,
 (b.adults+b.children+b.infants)::integer as billable_pax,
 b.unit_price,b.photo_juice_fee,b.status,b.pickup_time,
 case when b.status<>'confirmed' then 'pending_review'
      when b.unit_price<=0 then 'missing_unit_price'
      else 'ready_to_invoice' end as pricing_status
from public.bookings b
join public.offices o on o.id=b.office_id
left join public.trips t on t.id=b.trip_id
left join public.boats bt on bt.id=t.boat_id
where b.status not in ('cancelled','canceled')
and not exists(select 1 from public.invoice_items ii where ii.booking_id=b.id);
grant select on public.unbilled_booking_pricing_queue to authenticated;
