-- Validate fleet capacity and prevent duplicate vehicle names within a transfer company.
alter table public.vehicles
  add constraint vehicles_capacity_valid
  check (capacity is null or capacity between 1 and 100);

create unique index if not exists vehicles_company_name_unique
  on public.vehicles(company_id, lower(trim(vehicle_name)))
  where company_id is not null;
