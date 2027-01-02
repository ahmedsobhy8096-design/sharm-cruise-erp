create or replace view public.trip_profitability_summary
with (security_invoker = true)
as
with booking_totals as (
  select b.trip_id,b.currency,
    sum(b.adults+b.children+b.infants+b.complimentary_count)::integer as total_pax,
    sum(b.adults+b.children+b.infants)::integer as billable_pax,
    sum((b.adults+b.children+b.infants)::numeric*b.unit_price)::numeric(14,2) as booking_value,
    sum((b.adults+b.children+b.infants)::numeric*b.photo_juice_fee)::numeric(14,2) as photo_juice_value,
    sum(case when b.unit_price<=0 then b.adults+b.children+b.infants else 0 end)::integer as unpriced_pax,
    count(*)::integer as booking_count
  from public.bookings b where b.status not in ('cancelled','canceled') group by b.trip_id,b.currency
),
invoice_totals as (
  select b.trip_id,i.currency,sum(ii.amount)::numeric(14,2) as invoiced_value
  from public.invoice_items ii join public.invoices i on i.id=ii.invoice_id join public.bookings b on b.id=ii.booking_id
  where b.status not in ('cancelled','canceled') group by b.trip_id,i.currency
),
collection_totals as (
  select b.trip_id,p.currency,sum(p.amount)::numeric(14,2) as collected_value
  from public.payments p join public.bookings b on b.id=p.booking_id
  where b.status not in ('cancelled','canceled') group by b.trip_id,p.currency
),
expense_totals as (
  select e.trip_id,e.currency,sum(e.amount)::numeric(14,2) as operating_cost,
    sum(case when e.payment_method='cash' then e.amount else 0 end)::numeric(14,2) as cash_cost,
    count(*)::integer as expense_count
  from public.operational_expenses e where e.trip_id is not null group by e.trip_id,e.currency
),
keys as (
  select trip_id,currency from booking_totals union select trip_id,currency from invoice_totals
  union select trip_id,currency from collection_totals union select trip_id,currency from expense_totals
)
select t.id as trip_id,t.trip_date,t.boat_id,bt.name as boat_name,k.currency,
  coalesce(b.total_pax,0) as total_pax,coalesce(b.billable_pax,0) as billable_pax,
  coalesce(b.booking_count,0) as booking_count,
  coalesce(b.booking_value,0)::numeric(14,2) as booking_value,
  coalesce(b.photo_juice_value,0)::numeric(14,2) as photo_juice_value,
  coalesce(i.invoiced_value,0)::numeric(14,2) as invoiced_value,
  coalesce(c.collected_value,0)::numeric(14,2) as collected_value,
  coalesce(e.operating_cost,0)::numeric(14,2) as operating_cost,
  coalesce(e.cash_cost,0)::numeric(14,2) as cash_cost,
  coalesce(e.expense_count,0) as expense_count,
  case when coalesce(b.unpriced_pax,0)>0 then null::numeric(14,2)
       else (coalesce(b.booking_value,0)-coalesce(e.operating_cost,0))::numeric(14,2) end as estimated_ticket_margin,
  coalesce(b.unpriced_pax,0) as unpriced_pax
from keys k join public.trips t on t.id=k.trip_id join public.boats bt on bt.id=t.boat_id
left join booking_totals b on b.trip_id=k.trip_id and b.currency=k.currency
left join invoice_totals i on i.trip_id=k.trip_id and i.currency=k.currency
left join collection_totals c on c.trip_id=k.trip_id and c.currency=k.currency
left join expense_totals e on e.trip_id=k.trip_id and e.currency=k.currency;
grant select on public.trip_profitability_summary to authenticated;
