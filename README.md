# SHARM CRUISE ERP

SHARM CRUISE – DINNER CRUISE operations, booking, transfer and finance workspace.

## Current application
- `index.html` is the browser application entry point.
- The application uses Supabase Auth and the central Supabase database; local demo data is not the operational source of truth for authenticated use.
- `manifest.webmanifest` and `icon-v2.svg` provide the installable web-app metadata and approved yacht icon.
- The deployed GitHub Pages application is available at: https://ahmedsobhy8096-design.github.io/sharm-cruise-erp/

## Booking integrity
- Booking creation uses the database RPC `create_booking_atomic`.
- Trip, booking, transfer and optional initial collection are created in one database transaction.
- The form validates before locking and prevents repeat submissions while a save is in progress.
- Customer language is stored as `ar`, `en`, `ru` or `it`.
- The booking register does not display the customer's name; client records remain available in the clients module.

## Database and migrations
- Supabase project: `rqfkdagusitctapgjpuq`.
- Database migrations are in `supabase/migrations/`.
- The current migration set covers atomic booking workflow, FK indexes, traffic workbook staging reconciliation, RLS evaluation optimization and uniquely matched pickup-time restoration.
- The protected traffic workbook staging tables are not live booking imports.

## Important operational limits
- GitHub Pages deployment and source/database validation workflows have succeeded, but an authenticated end-to-end browser acceptance test is still outstanding.
- Historical traffic data has unresolved hotel and transfer-group discrepancies; ambiguous rows must not be imported.
- Existing historical bookings have not been given synthetic transfer, invoice or payment records.
- WhatsApp reminders currently use user-initiated click-to-chat. Automatic group ingestion and delivery-status webhooks require a configured WhatsApp Business provider/API.
- Leaked-password protection in Supabase Auth, backup/restore drills and final access-control review remain open before production readiness.
- Do not purchase a paid subscription or domain, or change project ownership/access, without the owner's explicit approval.

## Development checks
The GitHub Actions workflow validates browser JavaScript syntax and database migration/schema checks. A successful CI/deployment run is not a substitute for authenticated user acceptance testing, reconciliation, backups or restore testing.
