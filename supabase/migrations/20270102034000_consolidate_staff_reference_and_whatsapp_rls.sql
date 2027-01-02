begin;
drop policy if exists "operations manage dispatch route plans" on public.dispatch_route_plans;
drop policy if exists "staff read dispatch route plans" on public.dispatch_route_plans;
create policy "active staff read dispatch route plans" on public.dispatch_route_plans for select to authenticated using ((select public.current_staff_role()) is not null);
create policy "operations insert dispatch route plans" on public.dispatch_route_plans for insert to authenticated with check ((select public.current_staff_role()) in ('manager','operations'));
create policy "operations update dispatch route plans" on public.dispatch_route_plans for update to authenticated using ((select public.current_staff_role()) in ('manager','operations')) with check ((select public.current_staff_role()) in ('manager','operations'));
create policy "operations delete dispatch route plans" on public.dispatch_route_plans for delete to authenticated using ((select public.current_staff_role()) in ('manager','operations'));

drop policy if exists external_boat_companies_manager_write on public.external_boat_companies;
drop policy if exists external_boat_companies_staff_read on public.external_boat_companies;
create policy "active staff read external boat companies" on public.external_boat_companies for select to authenticated using ((select public.current_staff_role()) in ('manager','operations','accounts','marketing'));
create policy "manager insert external boat companies" on public.external_boat_companies for insert to authenticated with check ((select public.current_staff_role())='manager');
create policy "manager update external boat companies" on public.external_boat_companies for update to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
create policy "manager delete external boat companies" on public.external_boat_companies for delete to authenticated using ((select public.current_staff_role())='manager');

drop policy if exists "manager manage hotel group members" on public.hotel_group_members;
drop policy if exists "staff read hotel group members" on public.hotel_group_members;
create policy "active staff read hotel group members" on public.hotel_group_members for select to authenticated using ((select public.current_staff_role()) is not null);
create policy "manager insert hotel group members" on public.hotel_group_members for insert to authenticated with check ((select public.current_staff_role())='manager');
create policy "manager update hotel group members" on public.hotel_group_members for update to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
create policy "manager delete hotel group members" on public.hotel_group_members for delete to authenticated using ((select public.current_staff_role())='manager');

drop policy if exists "manager manage hotel groups" on public.hotel_groups;
drop policy if exists "staff read hotel groups" on public.hotel_groups;
create policy "active staff read hotel groups" on public.hotel_groups for select to authenticated using ((select public.current_staff_role()) is not null);
create policy "manager insert hotel groups" on public.hotel_groups for insert to authenticated with check ((select public.current_staff_role())='manager');
create policy "manager update hotel groups" on public.hotel_groups for update to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
create policy "manager delete hotel groups" on public.hotel_groups for delete to authenticated using ((select public.current_staff_role())='manager');

drop policy if exists "manager manage hotel receptions" on public.hotel_receptions;
drop policy if exists "staff read hotel receptions" on public.hotel_receptions;
create policy "active staff read hotel receptions" on public.hotel_receptions for select to authenticated using ((select public.current_staff_role()) is not null);
create policy "manager insert hotel receptions" on public.hotel_receptions for insert to authenticated with check ((select public.current_staff_role())='manager');
create policy "manager update hotel receptions" on public.hotel_receptions for update to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
create policy "manager delete hotel receptions" on public.hotel_receptions for delete to authenticated using ((select public.current_staff_role())='manager');

drop policy if exists "manager manage inventory items" on public.inventory_items;
drop policy if exists "staff read inventory items" on public.inventory_items;
create policy "active staff read inventory items" on public.inventory_items for select to authenticated using ((select public.current_staff_role()) is not null);
create policy "manager insert inventory items" on public.inventory_items for insert to authenticated with check ((select public.current_staff_role())='manager');
create policy "manager update inventory items" on public.inventory_items for update to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
create policy "manager delete inventory items" on public.inventory_items for delete to authenticated using ((select public.current_staff_role())='manager');

drop policy if exists "manager manage inventory movements" on public.inventory_movements;
drop policy if exists "staff read inventory movements" on public.inventory_movements;
create policy "active staff read inventory movements" on public.inventory_movements for select to authenticated using ((select public.current_staff_role()) is not null);
create policy "manager insert inventory movements" on public.inventory_movements for insert to authenticated with check ((select public.current_staff_role())='manager');
create policy "manager update inventory movements" on public.inventory_movements for update to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
create policy "manager delete inventory movements" on public.inventory_movements for delete to authenticated using ((select public.current_staff_role())='manager');

drop policy if exists "manager manage whatsapp cases" on public.whatsapp_intake_cases;
drop policy if exists "staff insert whatsapp cases" on public.whatsapp_intake_cases;
drop policy if exists "staff read whatsapp cases" on public.whatsapp_intake_cases;
create policy "active staff read whatsapp cases" on public.whatsapp_intake_cases for select to authenticated using ((select public.current_staff_role()) is not null);
create policy "operations insert whatsapp cases" on public.whatsapp_intake_cases for insert to authenticated with check ((select public.current_staff_role()) in ('manager','operations'));
create policy "manager update whatsapp cases" on public.whatsapp_intake_cases for update to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
create policy "manager delete whatsapp cases" on public.whatsapp_intake_cases for delete to authenticated using ((select public.current_staff_role())='manager');

drop policy if exists "manager manage whatsapp messages" on public.whatsapp_messages;
drop policy if exists "staff insert whatsapp messages" on public.whatsapp_messages;
drop policy if exists "staff read whatsapp messages" on public.whatsapp_messages;
create policy "active staff read whatsapp messages" on public.whatsapp_messages for select to authenticated using ((select public.current_staff_role()) is not null);
create policy "operations insert whatsapp messages" on public.whatsapp_messages for insert to authenticated with check ((select public.current_staff_role()) in ('manager','operations'));
create policy "manager update whatsapp messages" on public.whatsapp_messages for update to authenticated using ((select public.current_staff_role())='manager') with check ((select public.current_staff_role())='manager');
create policy "manager delete whatsapp messages" on public.whatsapp_messages for delete to authenticated using ((select public.current_staff_role())='manager');
commit;