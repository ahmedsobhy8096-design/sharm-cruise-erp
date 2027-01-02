# SHARM CRUISE ERP

SHARM CRUISE is a browser-based operations and finance application backed by Supabase.

## Application
- `index.html` — Arabic RTL application UI.
- Uses Supabase Auth and the central Supabase Postgres database.
- The app loads operational records from Supabase; localStorage is used only for the legacy/demo fallback and must not be treated as the operational source of truth.
- Leaflet/OpenStreetMap and Photon/OSRM are used for map display, candidate location lookup and road-route estimates. Candidate coordinates require manual review and verification.
- WhatsApp click-to-chat is a user-triggered handoff; it is not a connected WhatsApp Business API delivery integration.

## Database and migrations
- `supabase/migrations/` — ordered, versioned migrations for the live application schema and database safeguards.
- The authoritative schema is the result of the applied migration history in the Supabase project, not the older standalone SQL foundation draft.
- Before applying a migration, inspect the live migration history, test on an isolated branch or disposable database, verify rollback/recovery, and confirm that the migration does not alter or delete operational records.
- `database/SHARM_CRUISE_database_schema_v1.sql` and `database/SHARM_CRUISE_whatsapp_inbox_migration_v1.sql` are historical design drafts; they are not a current bootstrap schema and must not be applied to the live project as-is.
- `docs/SHARM_CRUISE_api_contract_v1.yaml` is a draft contract, not proof that all listed endpoints exist.

## Security and operational safety
- Supabase Auth identifies users; `user_profiles` and database Row Level Security (RLS) govern access.
- UI-side role checks are convenience only. Database policies and protected RPCs are the enforcement boundary.
- Do not expose service-role credentials in browser code. The browser may contain only the publishable/anon key protected by RLS.
- Never use destructive SQL or delete bookings, payments, hotels, users or audit records as part of a routine code fix.
- Do not invent hotel coordinates, vehicle records, route times, or operational data.
- Keep monetary amounts grouped by currency; never add unlike currencies without an approved conversion record.

## Current status
This repository contains an actively developed ERP, but a passing GitHub Actions check validates only the checks defined by that workflow. It does not prove every screen, database policy, live integration or business workflow is production-ready.

Before production acceptance, complete scenario-based tests for authentication, booking creation and duplicate prevention, hotel/reception linking, boat capacity, transfer capacity and round-trip dispatch, invoice creation, collections and reversals, cash handovers, expense classification, office aging, audit history, and role-based access. Confirm the live deployment separately from the development branch.

## Trial and billing
Keep the project on its existing free/trial configuration. Do not purchase a subscription, domain, paid API, or upgrade compute without explicit approval.
