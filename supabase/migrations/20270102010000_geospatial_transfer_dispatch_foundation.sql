-- SHARM CRUISE geospatial transfer dispatch foundation
-- Additive only: preserves existing hotels, vehicles, transfers and bookings.
alter table public.hotels
  add column if not exists latitude double precision,
  add column if not exists longitude double precision,
  add column if not exists geocode_status text not null default 'pending',
  add column if not exists geocode_source text,
  add column if not exists coordinates_verified_at timestamptz,
  add column if not exists map_notes text;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'hotels_latitude_range_check') then
    alter table public.hotels add constraint hotels_latitude_range_check check (latitude is null or latitude between -90 and 90);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'hotels_longitude_range_check') then
    alter table public.hotels add constraint hotels_longitude_range_check check (longitude is null or longitude between -180 and 180);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'hotels_geocode_status_check') then
    alter table public.hotels add constraint hotels_geocode_status_check check (geocode_status in ('pending','candidate','verified','needs_review','unmatched'));
  end if;
end $$;

create index if not exists hotels_geo_pending_idx on public.hotels (geocode_status, area_id);
alter table public.vehicles add column if not exists driver_name text, add column if not exists driver_phone text, add column if not exists notes text;

create table if not exists public.dispatch_route_plans (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete restrict,
  vehicle_id uuid not null references public.vehicles(id) on delete restrict,
  leg text not null default 'outbound' check (leg in ('outbound','return','round_trip')),
  status text not null default 'suggested' check (status in ('suggested','approved','active','completed','cancelled')),
  algorithm_version text not null default 'geo-cluster-v1',
  route_provider text not null default 'none' check (route_provider in ('none','osrm','google','manual')),
  ordered_stop_ids uuid[] not null default '{}',
  route_geometry jsonb not null default '{}'::jsonb,
  total_distance_m integer check (total_distance_m is null or total_distance_m >= 0),
  estimated_duration_s integer check (estimated_duration_s is null or estimated_duration_s >= 0),
  passenger_total integer not null default 0 check (passenger_total >= 0),
  capacity_snapshot integer check (capacity_snapshot is null or capacity_snapshot > 0),
  uturn_count integer not null default 0 check (uturn_count >= 0),
  warnings jsonb not null default '[]'::jsonb,
  generated_at timestamptz not null default now(),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  created_by uuid references auth.users(id),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists dispatch_route_plans_trip_idx on public.dispatch_route_plans (trip_id, status);
create index if not exists dispatch_route_plans_vehicle_idx on public.dispatch_route_plans (vehicle_id, trip_id);
alter table public.transfers
  add column if not exists route_plan_id uuid references public.dispatch_route_plans(id) on delete set null,
  add column if not exists route_sequence integer,
  add column if not exists distance_from_previous_m integer,
  add column if not exists duration_from_previous_s integer;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'transfers_route_sequence_check') then
    alter table public.transfers add constraint transfers_route_sequence_check check (route_sequence is null or route_sequence > 0);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'transfers_route_distance_check') then
    alter table public.transfers add constraint transfers_route_distance_check check (distance_from_previous_m is null or distance_from_previous_m >= 0);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'transfers_route_duration_check') then
    alter table public.transfers add constraint transfers_route_duration_check check (duration_from_previous_s is null or duration_from_previous_s >= 0);
  end if;
end $$;
create index if not exists transfers_route_plan_sequence_idx on public.transfers (route_plan_id, route_sequence);
alter table public.dispatch_route_plans enable row level security;
drop policy if exists "staff read dispatch route plans" on public.dispatch_route_plans;
create policy "staff read dispatch route plans" on public.dispatch_route_plans for select to authenticated using (true);
drop policy if exists "operations manage dispatch route plans" on public.dispatch_route_plans;
create policy "operations manage dispatch route plans" on public.dispatch_route_plans for all to authenticated
  using ((select role from public.user_profiles where user_id = (select auth.uid())) in ('manager','operations'))
  with check ((select role from public.user_profiles where user_id = (select auth.uid())) in ('manager','operations'));
grant select, insert, update, delete on public.dispatch_route_plans to authenticated;
