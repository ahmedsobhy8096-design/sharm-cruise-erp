-- Cover the nine foreign keys flagged by the Supabase performance advisor.
create index if not exists clients_hotel_id_idx on public.clients(hotel_id);
create index if not exists inventory_items_created_by_idx on public.inventory_items(created_by);
create index if not exists inventory_movements_created_by_idx on public.inventory_movements(created_by);
create index if not exists inventory_movements_item_id_idx on public.inventory_movements(item_id);
create index if not exists payments_booking_id_idx on public.payments(booking_id);
create index if not exists whatsapp_intake_cases_booking_id_idx on public.whatsapp_intake_cases(booking_id);
create index if not exists whatsapp_intake_cases_created_by_idx on public.whatsapp_intake_cases(created_by);
create index if not exists whatsapp_messages_created_by_idx on public.whatsapp_messages(created_by);
create index if not exists whatsapp_messages_intake_case_id_idx on public.whatsapp_messages(intake_case_id);
