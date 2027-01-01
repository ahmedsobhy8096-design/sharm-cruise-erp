-- Restore missing pickup times only where matched staging data has one unambiguous value.
with candidates as (
  select b.id,
         min(nullif(r.payload->>'pickup_time','')) as pickup_time,
         count(distinct nullif(r.payload->>'pickup_time','')) as distinct_times
  from public.bookings b
  join public.traffic_import_rows r on r.matched_booking_id=b.id
  where b.pickup_time is null
  group by b.id
)
update public.bookings b
set pickup_time=c.pickup_time::time
from candidates c
where b.id=c.id
  and c.distinct_times=1
  and c.pickup_time is not null
  and b.pickup_time is null;
