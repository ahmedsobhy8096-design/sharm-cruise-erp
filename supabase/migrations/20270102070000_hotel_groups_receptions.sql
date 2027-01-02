create table if not exists public.hotel_groups (
  id uuid primary key default gen_random_uuid(),
  group_key text not null unique,
  name text not null,
  area_id uuid references public.areas(id) on delete set null,
  notes text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.hotel_group_members (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.hotel_groups(id) on delete cascade,
  hotel_id uuid not null references public.hotels(id) on delete restrict,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique(group_id,hotel_id),
  unique(hotel_id)
);
create table if not exists public.hotel_receptions (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.hotel_groups(id) on delete cascade,
  hotel_id uuid not null references public.hotels(id) on delete restrict,
  reception_key text not null,
  name text not null,
  latitude double precision,
  longitude double precision,
  geocode_status text not null default 'pending' check (geocode_status in ('pending','candidate','verified')),
  geocode_source text,
  map_notes text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(group_id,reception_key),
  check ((latitude is null and longitude is null) or (latitude between -90 and 90 and longitude between -180 and 180))
);
alter table public.bookings add column if not exists reception_id uuid references public.hotel_receptions(id) on delete restrict;
alter table public.transfers add column if not exists reception_id uuid references public.hotel_receptions(id) on delete restrict;
create index if not exists hotel_group_members_group_idx on public.hotel_group_members(group_id) where is_active;
create index if not exists hotel_receptions_group_idx on public.hotel_receptions(group_id) where is_active;
create index if not exists bookings_reception_idx on public.bookings(reception_id) where reception_id is not null;
create index if not exists transfers_reception_idx on public.transfers(reception_id) where reception_id is not null;
create or replace function public.validate_booking_reception_match()
returns trigger language plpgsql set search_path = public as $$
declare reception_hotel uuid;
begin
  if new.reception_id is null then return new; end if;
  select hotel_id into reception_hotel from public.hotel_receptions where id=new.reception_id and is_active;
  if reception_hotel is null then raise exception 'Selected reception is inactive or does not exist'; end if;
  if new.hotel_id is distinct from reception_hotel then raise exception 'Selected reception does not belong to the selected hotel'; end if;
  return new;
end;
$$;
drop trigger if exists bookings_validate_reception_match on public.bookings;
create trigger bookings_validate_reception_match before insert or update of hotel_id,reception_id on public.bookings for each row execute function public.validate_booking_reception_match();
alter table public.hotel_groups enable row level security;
alter table public.hotel_group_members enable row level security;
alter table public.hotel_receptions enable row level security;
drop policy if exists "staff read hotel groups" on public.hotel_groups;
create policy "staff read hotel groups" on public.hotel_groups for select to authenticated using ((select public.current_staff_role()) is not null);
drop policy if exists "manager manage hotel groups" on public.hotel_groups;
create policy "manager manage hotel groups" on public.hotel_groups for all to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
drop policy if exists "staff read hotel group members" on public.hotel_group_members;
create policy "staff read hotel group members" on public.hotel_group_members for select to authenticated using ((select public.current_staff_role()) is not null);
drop policy if exists "manager manage hotel group members" on public.hotel_group_members;
create policy "manager manage hotel group members" on public.hotel_group_members for all to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
drop policy if exists "staff read hotel receptions" on public.hotel_receptions;
create policy "staff read hotel receptions" on public.hotel_receptions for select to authenticated using ((select public.current_staff_role()) is not null);
drop policy if exists "manager manage hotel receptions" on public.hotel_receptions;
create policy "manager manage hotel receptions" on public.hotel_receptions for all to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
grant select,insert,update,delete on public.hotel_groups,public.hotel_group_members,public.hotel_receptions to authenticated;
insert into public.hotel_groups(group_key,name,area_id,notes)
select 'charmillion_nabq','Charmillion Resort Complex',h.area_id,'Shared geographic dispatch cluster; three distinct hotel booking destinations and reception points.'
from public.hotels h where h.name='Charmillion Club Resort' and h.is_active
on conflict(group_key) do update set name=excluded.name,area_id=excluded.area_id,notes=excluded.notes,updated_at=now();
insert into public.hotel_groups(group_key,name,area_id,notes)
select 'rixos_radamis','Rixos Radamis Complex',h.area_id,'One resort complex with three separately selectable guest reception destinations: Blue Planet, Tirana, and Radamis Sharm.'
from public.hotels h where h.name='Rixos Radamis' and h.is_active
on conflict(group_key) do update set name=excluded.name,area_id=excluded.area_id,notes=excluded.notes,updated_at=now();
insert into public.hotel_group_members(group_id,hotel_id)
select g.id,h.id from public.hotel_groups g join public.hotels h on h.is_active and (
(g.group_key='charmillion_nabq' and h.name in ('Charmillion Club Resort','Charmillion Sea Life Resort','Charmillion Gardens Aquapark')) or
(g.group_key='rixos_radamis' and h.name='Rixos Radamis'))
on conflict(hotel_id) do update set group_id=excluded.group_id,is_active=true;
insert into public.hotel_receptions(group_id,hotel_id,reception_key,name,map_notes)
select g.id,h.id,r.reception_key,r.name,r.map_notes
from (values
('charmillion_nabq','charmillion_club','Charmillion Club Resort Reception','Separate Club Resort reception/drop-off; verify exact vehicle entrance.'),
('charmillion_nabq','charmillion_sea_life','Charmillion Sea Life Reception','Separate Sea Life reception/drop-off; verify exact vehicle entrance.'),
('charmillion_nabq','charmillion_gardens','Charmillion Gardens Reception','Separate Gardens Aqua Park reception/drop-off; verify exact vehicle entrance.'),
('rixos_radamis','blue_planet','Blue Planet Reception','User-confirmed distinct reception; GPS pin pending.'),
('rixos_radamis','tirana','Tirana Reception','User-confirmed distinct reception; GPS pin pending.'),
('rixos_radamis','radamis_sharm','Radamis Sharm Reception','User-confirmed distinct reception; GPS pin pending.')
) as r(group_key,reception_key,name,map_notes)
join public.hotel_groups g on g.group_key=r.group_key
join public.hotels h on h.is_active and (
(r.group_key='charmillion_nabq' and ((r.reception_key='charmillion_club' and h.name='Charmillion Club Resort') or (r.reception_key='charmillion_sea_life' and h.name='Charmillion Sea Life Resort') or (r.reception_key='charmillion_gardens' and h.name='Charmillion Gardens Aquapark'))) or
(r.group_key='rixos_radamis' and h.name='Rixos Radamis'))
on conflict(group_id,reception_key) do update set hotel_id=excluded.hotel_id,name=excluded.name,map_notes=excluded.map_notes,updated_at=now();
create or replace function public.create_booking_atomic(p jsonb)
returns text language plpgsql set search_path to 'public','pg_temp'
as $function$
declare
 v_trip uuid; v_capacity integer; v_total_pax integer; b public.bookings; v_id uuid; v_no text;
 v_pay_amount numeric:=coalesce((p->>'pay_amount')::numeric,0); v_pay_currency text:=p->>'pay_currency';
 v_reception uuid:=nullif(p->>'reception_id','')::uuid;
begin
 if auth.uid() is null then raise exception 'يلزم تسجيل الدخول' using errcode='42501'; end if;
 if public.current_staff_role() is distinct from 'manager' then raise exception 'تسجيل الحجوزات يحتاج اعتماد المدير' using errcode='42501'; end if;
 if p->>'trip_date' is null or p->>'boat_id' is null then raise exception 'تاريخ الرحلة والمركب مطلوبان'; end if;
 v_total_pax:=coalesce((p->>'adults')::integer,0)+coalesce((p->>'children')::integer,0)+coalesce((p->>'infants')::integer,0)+coalesce((p->>'complimentary_count')::integer,0);
 if v_total_pax<=0 then raise exception 'أدخل عدد الركاب بما فيهم COMPLIMENTARY'; end if;
 if coalesce((p->>'complimentary_count')::integer,0)<0 then raise exception 'عدد COMPLIMENTARY لا يمكن أن يكون سالباً'; end if;
 if coalesce((p->>'photo_juice_fee')::numeric,100)<0 then raise exception 'رسوم التصوير والعصير لا يمكن أن تكون سالبة'; end if;
 if coalesce(p->>'customer_language','en') not in ('ar','en','ru','it') then raise exception 'لغة العميل غير مدعومة'; end if;
 if v_pay_amount<0 then raise exception 'مبلغ التحصيل لا يمكن أن يكون سالباً'; end if;
 if v_pay_amount>0 and (v_pay_currency is null or v_pay_currency not in ('EGP','EUR','USD','GBP','JOD')) then raise exception 'اختر عملة صحيحة للتحصيل'; end if;
 if v_reception is not null and not exists(select 1 from public.hotel_receptions r where r.id=v_reception and r.hotel_id=(p->>'hotel_id')::uuid and r.is_active) then raise exception 'نقطة الاستقبال لا تتبع الفندق المختار أو غير مفعلة'; end if;
 select licensed_capacity into v_capacity from public.boats where id=(p->>'boat_id')::uuid and is_active=true;
 if not found then raise exception 'المركب غير موجود أو غير مفعل'; end if;
 if v_capacity is not null and v_total_pax>v_capacity then raise exception 'عدد الركاب يتجاوز السعة المرخصة للمركب'; end if;
 perform pg_advisory_xact_lock(hashtextextended((p->>'trip_date')||(p->>'boat_id'),0));
 select id into v_trip from trips where trip_date=(p->>'trip_date')::date and boat_id=(p->>'boat_id')::uuid limit 1;
 if v_trip is null then insert into trips(trip_date,boat_id,trip_type,status,pier_fee) values((p->>'trip_date')::date,(p->>'boat_id')::uuid,'regular','scheduled',5000) returning id into v_trip; end if;
 b:=jsonb_populate_record(null::bookings,p);
 insert into bookings(trip_id,office_id,hotel_id,client_id,client_name,client_phone,adults,children,infants,complimentary_count,pickup_time,currency,unit_price,photo_juice_fee,special_requests,notes,status,customer_language,reception_id)
 values(v_trip,b.office_id,b.hotel_id,b.client_id,b.client_name,b.client_phone,b.adults,b.children,b.infants,coalesce(b.complimentary_count,0),b.pickup_time,b.currency,b.unit_price,coalesce(b.photo_juice_fee,100),b.special_requests,b.notes,'confirmed',coalesce(p->>'customer_language','en'),v_reception)
 returning id,booking_no::text into v_id,v_no;
 insert into transfers(trip_id,booking_id,pickup_hotel_id,reception_id,pickup_time,passenger_count,direction,status,notes)
 values(v_trip,v_id,b.hotel_id,v_reception,b.pickup_time,v_total_pax,'round_trip','planned','Auto-created from booking SC-'||v_no);
 if v_pay_amount>0 then insert into payments(office_id,booking_id,amount,currency,received_by,notes) values(b.office_id,v_id,v_pay_amount,v_pay_currency,auth.uid(),'تحصيل مرتبط بالحجز SC-'||v_no); end if;
 return v_no;
end;
$function$;
