create or replace view public.office_invoice_aging
with (security_invoker=true)
as
select ib.id as invoice_id,ib.invoice_no,ib.office_id,ib.office_name,ib.currency,ib.invoice_date,ib.status,
 ib.total_amount,ib.paid_amount,ib.balance,
 greatest(current_date-ib.invoice_date,0)::integer as age_days,
 case
  when ib.balance<=0 or ib.status='cancelled' then 'closed'
  when current_date-ib.invoice_date>=30 then '30+'
  when current_date-ib.invoice_date>=25 then '25-29'
  when current_date-ib.invoice_date>=20 then '20-24'
  when current_date-ib.invoice_date>=15 then '15-19'
  when current_date-ib.invoice_date>=10 then '10-14'
  else '0-9'
 end as aging_bucket
from public.invoice_balances ib;
grant select on public.office_invoice_aging to authenticated;
