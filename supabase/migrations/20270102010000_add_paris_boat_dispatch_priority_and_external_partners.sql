-- Add Paris as the first dispatch-priority boat and record confirmed capacities.
alter table public.boats
  add column if not exists dispatch_priority integer;

update public.boats
set licensed_capacity = 44,
    dispatch_priority = 2,
    is_active = false,
    notes = 'Licensed capacity confirmed by owner: 44 passengers. Currently unavailable; priority 2.'
where lower(name) = lower('C Life');

update public.boats
set licensed_capacity = 43,
    dispatch_priority = 4,
    is_active = false,
    notes = 'Licensed capacity confirmed by owner: 43 passengers. Currently unavailable; priority 4.'
where lower(name) = lower('Sea Crab');

update public.boats
set dispatch_priority = 3,
    is_active = false,
    notes = coalesce(notes || ' | ', '') || 'Currently unavailable; dispatch priority 3.'
where lower(name) = lower('Santorini');

insert into public.boats (name, licensed_capacity, crew_count, notes, is_active, dispatch_priority)
select 'Paris', 60, 0, 'New primary dispatch boat; capacity 60 passengers; priority 1.', true, 1
where not exists (select 1 from public.boats where lower(name) = lower('Paris'));

update public.boats
set licensed_capacity = 60,
    dispatch_priority = 1,
    is_active = true,
    notes = 'New primary dispatch boat; capacity 60 passengers; priority 1.'
where lower(name) = lower('Paris');

-- Keep external overflow partners separate from transfer/transport companies.
create table if not exists public.external_boat_companies (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  dispatch_priority integer not null unique check (dispatch_priority > 0),
  is_active boolean not null default true,
  notes text,
  created_at timestamptz not null default now()
);

insert into public.external_boat_companies (name, dispatch_priority, is_active, notes)
values
  ('Temple', 1, true, 'External overflow partner; first preference.'),
  ('Fantasia', 2, true, 'External overflow partner; second preference.'),
  ('Fantastic', 3, true, 'External overflow partner; third preference.'),
  ('Luxury', 4, true, 'External overflow partner; fourth preference.')
on conflict (name) do update
set dispatch_priority = excluded.dispatch_priority,
    is_active = excluded.is_active,
    notes = excluded.notes;

create index if not exists idx_boats_dispatch_priority
  on public.boats (dispatch_priority)
  where dispatch_priority is not null;
