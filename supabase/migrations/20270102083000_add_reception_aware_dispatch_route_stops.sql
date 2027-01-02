-- Preserve distinct reception stops independently from hotel IDs.
alter table public.dispatch_route_plans
  add column if not exists ordered_stop_reception_ids uuid[] not null default '{}'::uuid[];

create index if not exists transfers_reception_id_idx
  on public.transfers(reception_id)
  where reception_id is not null;

-- Keep each transfer's reception in sync with its booking and reject cross-hotel reception IDs.
create or replace function public.sync_transfer_reception()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_booking_hotel uuid;
  v_booking_reception uuid;
  v_reception_hotel uuid;
  v_reception_active boolean;
begin
  select b.hotel_id, b.reception_id
    into v_booking_hotel, v_booking_reception
  from public.bookings b
  where b.id = new.booking_id;

  if not found then
    raise exception 'Transfer booking does not exist';
  end if;

  if new.reception_id is null then
    new.reception_id := v_booking_reception;
  elsif new.reception_id is distinct from v_booking_reception then
    raise exception 'Transfer reception must match its booking reception';
  end if;

  if new.reception_id is not null then
    select hr.hotel_id, hr.is_active
      into v_reception_hotel, v_reception_active
    from public.hotel_receptions hr
    where hr.id = new.reception_id;

    if not found or not v_reception_active or v_reception_hotel is distinct from v_booking_hotel then
      raise exception 'Transfer reception is inactive or does not belong to the booking hotel';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_sync_transfer_reception on public.transfers;
create trigger trg_sync_transfer_reception
before insert or update of booking_id, reception_id
on public.transfers
for each row execute function public.sync_transfer_reception();

update public.transfers t
set reception_id = b.reception_id
from public.bookings b
where b.id = t.booking_id
  and t.reception_id is distinct from b.reception_id;

comment on column public.dispatch_route_plans.ordered_stop_reception_ids is
  'Ordered distinct reception stop IDs; authoritative stop identity when bookings use resort receptions. Empty for legacy hotel-only routes.';
