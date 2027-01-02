create index if not exists operational_expenses_trip_date_currency_idx
  on public.operational_expenses (trip_id, expense_date, currency)
  where trip_id is not null;

comment on column public.operational_expenses.trip_id is
  'Optional trip allocation. Null means a general operating expense not allocated to a specific trip.';
