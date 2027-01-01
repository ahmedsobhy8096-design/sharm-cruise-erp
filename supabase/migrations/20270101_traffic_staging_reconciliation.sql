-- Reconcile workbook staging rows against existing live bookings without importing duplicates.
begin;
alter table public.traffic_import_rows
  add column if not exists matched_booking_id uuid references public.bookings(id);
with matches as (
  select r.id as row_id,min(b.id::text)::uuid as booking_id,count(b.id) as n
  from public.traffic_import_rows r
  join public.traffic_import_batches bt on bt.id=r.batch_id
  join public.offices o on lower(trim(o.name))=lower(trim(r.payload->>'company'))
  join public.hotels h on lower(trim(h.name))=lower(trim(r.payload->>'hotel'))
  join public.trips t on t.trip_date=bt.trip_date
  join public.bookings b on b.trip_id=t.id
    and b.office_id=o.id and b.hotel_id=h.id
    and b.adults=coalesce((r.payload->>'adults')::integer,0)
    and b.children=coalesce((r.payload->>'children')::integer,0)
    and b.infants=coalesce((r.payload->>'infants')::integer,0)
  group by r.id
)
update public.traffic_import_rows r
set matched_booking_id=m.booking_id,
    reconciliation_status=case when r.reconciliation_status='pending' then 'matched' else r.reconciliation_status end,
    review_note=case when r.reconciliation_status='conflict'
      then coalesce(r.review_note,'')||' Existing database booking matched; alternate sheet hotel remains conflicting.'
      else 'Matched existing live booking; duplicate source sheet retained as an alternate record.' end
from matches m
where r.id=m.row_id and m.n=1 and r.matched_booking_id is null;
commit;

create index if not exists traffic_import_rows_matched_booking_id_idx on public.traffic_import_rows(matched_booking_id);
