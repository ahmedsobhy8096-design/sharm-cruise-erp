alter table public.external_boat_companies
  add column if not exists whatsapp_phone text null;

comment on column public.external_boat_companies.whatsapp_phone is
  'WhatsApp phone in international format, digits with country code; optional until supplied by manager.';
