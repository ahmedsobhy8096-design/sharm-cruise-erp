-- Preserve imported traffic sheets for reconciliation before creating live bookings.
-- Additive only: no existing booking, invoice, collection, or trip rows are changed.
create table if not exists public.traffic_import_batches (
  id uuid primary key default gen_random_uuid(),
  source_file text not null,
  trip_date date not null,
  import_status text not null default 'needs_reconciliation'
    check (import_status in ('needs_reconciliation','approved_for_import','imported','rejected')),
  source_sheets jsonb not null default '[]'::jsonb,
  notes text,
  created_at timestamptz not null default now()
);

create table if not exists public.traffic_import_rows (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.traffic_import_batches(id) on delete cascade,
  source_sheet text not null,
  source_row integer not null check (source_row > 0),
  row_kind text not null default 'raw'
    check (row_kind in ('booking','transfer_note','group_total','raw')),
  payload jsonb not null,
  reconciliation_status text not null default 'pending'
    check (reconciliation_status in ('pending','matched','conflict','approved','excluded')),
  review_note text,
  created_at timestamptz not null default now(),
  unique(batch_id, source_sheet, source_row)
);

create index if not exists traffic_import_rows_batch_idx
  on public.traffic_import_rows(batch_id, source_sheet, source_row);

alter table public.traffic_import_batches enable row level security;
alter table public.traffic_import_rows enable row level security;

insert into public.traffic_import_batches
  (source_file, trip_date, source_sheets, notes)
values
  ('SHARM CRUISE  traffic 31-12-2026.xlsx', date '2026-12-31',
   '[{"sheet":"DINNER .","booking_rows":11,"group_count":5,"passengers":34},{"sheet":"Sheet2","booking_rows":11,"group_count":3,"passengers":34}]'::jsonb,
   'Imported workbook variants are preserved for reconciliation. No live bookings are created until owner review resolves the hotel and transfer-group differences.');
