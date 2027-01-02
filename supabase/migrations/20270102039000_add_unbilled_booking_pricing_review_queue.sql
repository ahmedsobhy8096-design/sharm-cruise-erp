create or replace view public.unbilled_booking_pricing_queue
with (security_invoker=true)
as
select b.id as booking_id,b.booking_no,b.office_id,o.name as office_name,b.trip_id,t.trip_date,bt.name as boat_name,
 b.currency,b.adults,b.children,b.infants,b.complimentary_count,
 (b.adults+b.children+b.infants)::integer as billable_pax,
 b.unit_price,b.photo_juice_fee,b.status,b.pickup_time,
 case when b.unit_price<=0 then 'missing_unit_price' else 'ready_to_invoice' end as pricing_status
from public.bookings b
join public.offices o on o.id=b.office_id
left join public.trips t on t.id=b.trip_id
left join public.boats bt on bt.id=t.boat_id
where b.status not in ('cancelled','canceled')
and not exists(select 1 from public.invoice_items ii where ii.booking_id=b.id);
grant select on public.unbilled_booking_pricing_queue to authenticated;
