# SHARM CRUISE ERP

SHARM CRUISE is a Supabase-backed operations ERP prototype for the dinner-cruise business. It is independent from Liberty Catamaran.

## Application
- `index.html` — Arabic RTL web application with responsive booking, transfer, finance, inventory and WhatsApp intake screens.
- The application authenticates through Supabase Auth and loads operational records from the central Supabase database.
- Browser localStorage still contains legacy/demo fallback data. It is not the authoritative source after a successful authenticated remote load.
- The browser uses a Supabase publishable key only. Never place a service-role key or other server secret in this file.

## Database and migrations
- `supabase/migrations/` — ordered, versioned SQL migrations.
- Core tables cover boats, trips, offices, hotels, bookings, transfers, clients, invoices, payments, cash handovers, operational expenses, inventory, audit and WhatsApp intake.
- Booking creation is routed through `create_booking_atomic(jsonb)`, which validates the manager role and creates the booking, planned transfer and optional initial collection in one transaction.
- Customer reminder language is stored per booking: Arabic, English, Russian or Italian.
- Finance and cash handover controls are enforced by database policies and audited workflows.

## Current implementation status (2027-01-01)
- Atomic booking RPC and UI integration are implemented and syntax-checked.
- Booking submission is locked against repeat clicks while saving.
- Five missing pickup times were restored from uniquely matched source workbook rows.
- The 31-Dec-2026 workbook remains in protected staging: 20 source rows are linked to existing bookings; the DIVE INN/HADABA discrepancy remains unresolved. No duplicate bookings were imported.
- Ten foreign-key indexes and RLS helper-evaluation migration are registered.
- A rollback-only manager-context database smoke test exercised booking, transfer and collection creation without leaving test rows.

## Not production-ready
- A real authenticated browser booking round-trip still requires acceptance testing.
- Historical transfer assignments and pickup-time gaps need reconciliation; do not invent drivers, vehicles, or completion states.
- Supabase advisor warnings remain for multiple permissive policies and auth initialization-plan evaluation; do not weaken role boundaries merely to remove warnings.
- Leaked-password protection must be enabled in Supabase Auth settings.
- WhatsApp Business API/webhook ingestion, backup/restore drills, repository privacy verification and production deployment remain outstanding.
- Do not purchase a paid plan or domain without explicit owner approval.

## Safety rules
- Never import ambiguous source rows into live bookings.
- Never combine different currencies without an approved exchange rate.
- Keep the 5,000 EGP pier authority fee separate from office collections and boat/crew rental costs.
- Never expose service-role credentials in client-side files.
- Reliability comes from staged testing, authorization, reconciliation, backups and restore drills; do not promise literal zero defects.
