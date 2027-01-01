create or replace function public.create_consolidated_invoice(
  p_office_id uuid,
  p_currency text,
  p_notes text default null
)
returns table(invoice_id uuid, invoice_no bigint, item_count integer)
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare v_invoice_id uuid; v_invoice_no bigint; v_count integer;
begin
  if auth.uid() is null then raise exception 'يلزم تسجيل الدخول'; end if;
  if public.current_staff_role() not in ('manager','accounts') then raise exception 'ليس لديك صلاحية إنشاء الفواتير'; end if;
  if p_currency not in ('EGP','USD','EUR','GBP','JOD') then raise exception 'عملة غير مدعومة'; end if;
  perform b.id from public.bookings b
  where b.office_id=p_office_id and b.currency=p_currency and b.status <> 'cancelled'
    and not exists(select 1 from public.invoice_items ii where ii.booking_id=b.id)
  order by b.created_at,b.id for update;
  if not found then raise exception 'لا توجد حجوزات غير مفوترة للمكتب بهذه العملة'; end if;
  insert into public.invoices(office_id,currency,notes,status)
  values(p_office_id,p_currency,nullif(trim(coalesce(p_notes,'')),'') ,'open')
  returning id,invoices.invoice_no into v_invoice_id,v_invoice_no;
  insert into public.invoice_items(invoice_id,booking_id,description,quantity,unit_price)
  select v_invoice_id,b.id,'حجز SC-'||b.booking_no::text||' · '||t.trip_date::text,
    (b.adults+b.children+b.infants)::numeric,b.unit_price
  from public.bookings b join public.trips t on t.id=b.trip_id
  where b.office_id=p_office_id and b.currency=p_currency and b.status <> 'cancelled'
    and not exists(select 1 from public.invoice_items ii where ii.booking_id=b.id)
  order by b.created_at,b.id;
  get diagnostics v_count=row_count;
  if v_count=0 then raise exception 'لم يتم العثور على حجوزات قابلة للفوترة'; end if;
  return query select v_invoice_id,v_invoice_no,v_count;
end;
$$;
revoke all on function public.create_consolidated_invoice(uuid,text,text) from public;
grant execute on function public.create_consolidated_invoice(uuid,text,text) to authenticated;
