create unique index if not exists invoice_items_one_invoice_per_booking
on public.invoice_items(booking_id)
where booking_id is not null;

create or replace function public.record_collection_atomic(
  p_office_id uuid,
  p_amount numeric,
  p_currency text,
  p_payment_method text default null,
  p_invoice_no text default null,
  p_booking_no text default null,
  p_notes text default null
) returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_invoice_id uuid := null;
  v_booking_id uuid := null;
  v_invoice_currency text;
  v_invoice_status text;
  v_balance numeric;
  v_total numeric;
  v_receipt_no bigint;
begin
  if auth.uid() is null or public.current_staff_role() not in ('manager','accounts') then
    raise exception 'تسجيل التحصيل متاح للحسابات والمدير فقط' using errcode='42501';
  end if;
  if p_office_id is null or not exists(select 1 from public.offices where id=p_office_id) then
    raise exception 'المكتب غير موجود';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'مبلغ التحصيل لازم يكون أكبر من صفر';
  end if;
  if p_currency not in ('EGP','EUR','USD','GBP','JOD') then
    raise exception 'عملة التحصيل غير مدعومة';
  end if;
  if nullif(trim(coalesce(p_booking_no,'')),'') is not null then
    select id into v_booking_id from public.bookings
     where booking_no::text=regexp_replace(trim(p_booking_no),'^SC-','','i')
       and office_id=p_office_id for update;
    if v_booking_id is null then raise exception 'رقم الحجز غير موجود لهذا المكتب'; end if;
  end if;
  if nullif(trim(coalesce(p_invoice_no,'')),'') is not null then
    select id,currency,status into v_invoice_id,v_invoice_currency,v_invoice_status
      from public.invoices
     where invoice_no::text=regexp_replace(trim(p_invoice_no),'^INV-','','i')
       and office_id=p_office_id for update;
    if v_invoice_id is null then raise exception 'الفاتورة غير موجودة لهذا المكتب'; end if;
    if v_invoice_currency is distinct from p_currency then raise exception 'عملة التحصيل لا تطابق عملة الفاتورة'; end if;
    if v_invoice_status='cancelled' then raise exception 'لا يمكن التحصيل على فاتورة ملغاة'; end if;
    select balance,total_amount into v_balance,v_total from public.invoice_balances where id=v_invoice_id;
    if coalesce(v_balance,0)<=0 then raise exception 'الفاتورة مسددة بالكامل بالفعل'; end if;
    if p_amount > v_balance then raise exception 'مبلغ التحصيل أكبر من الرصيد المتبقي للفاتورة'; end if;
  end if;
  insert into public.payments(office_id,invoice_id,booking_id,amount,currency,payment_method,received_by,notes)
  values(p_office_id,v_invoice_id,v_booking_id,p_amount,p_currency,nullif(trim(coalesce(p_payment_method,'')),''),auth.uid(),nullif(trim(coalesce(p_notes,'')),''))
  returning receipt_no into v_receipt_no;
  if v_invoice_id is not null then
    select balance,total_amount into v_balance,v_total from public.invoice_balances where id=v_invoice_id;
    update public.invoices set status=case when coalesce(v_balance,0)<=0 then 'paid'
      when coalesce(v_balance,0)<coalesce(v_total,0) then 'part_paid' else 'open' end
    where id=v_invoice_id;
  end if;
  return v_receipt_no;
end;
$$;
revoke all on function public.record_collection_atomic(uuid,numeric,text,text,text,text,text) from public, anon;
grant execute on function public.record_collection_atomic(uuid,numeric,text,text,text,text,text) to authenticated;
