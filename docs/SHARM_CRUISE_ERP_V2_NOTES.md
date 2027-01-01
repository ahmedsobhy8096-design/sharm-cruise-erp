# SHARM CRUISE ERP — V2 implementation notes

## Delivered and verified
- The current source is integrated into `main`; the stale Claude review branch is not the release base.
- The browser application uses Supabase Auth and the central Supabase database.
- Booking submission calls `create_booking_atomic`: trip, booking, planned transfer and optional initial collection are committed in one transaction.
- The form validates first, locks during save to prevent repeated submissions, and restores its state after a failed request.
- Booking language is persisted as Arabic, English, Russian or Italian.
- Customer name is excluded from the booking-list display projection; the client module remains separate.
- Database-side manager authorization rejects missing/non-manager roles. Passenger, language, collection amount and currency validation are enforced by the RPC.
- Supabase migrations have been applied and registered for the atomic booking workflow, foreign-key indexes, traffic staging reconciliation, RLS optimization and pickup-time restoration.
- The 10 required foreign-key indexes are present.
- A rollback-only manager-context RPC smoke test passed; a non-manager authorization test was rejected as expected. No test records were left behind.
- The latest merge triggered successful source/database validation and GitHub Pages deployment.
- The existing approved yacht app icon is retained as `icon-v2.svg`.

## 31-Dec-2026 traffic workbook
- 22 source rows are held in protected staging; 20 match existing live bookings.
- Five pickup times were restored only where the source match was unique: SC-12, SC-13, SC-20, SC-23 and SC-24.
- The source sheets are alternate versions, not two independent sets of bookings.
- The DIVE INN / HADABA hotel conflict and transfer-group discrepancy remain unresolved.
- No new bookings were imported from the workbook. Do not import ambiguous rows.

## Current operational caveats
- Historical database records were not backfilled with invented transfer, invoice or payment rows.
- A current-day trip record was found with incomplete pickup/transfer data; it must be reconciled against the operator's real dispatch information rather than assigned a guessed pickup time or marked completed.
- The application has not yet passed a real authenticated browser booking round-trip test.
- The GitHub Pages deploy job succeeded, but a public page fetch from the available verification client was inconclusive. Confirm sign-in and the booking flow on the user's device.
- WhatsApp click-to-chat is user initiated. Automatic WhatsApp group intake requires a WhatsApp Business API/provider and webhook configuration.
- Supabase Auth leaked-password protection is still disabled. Multiple permissive RLS policies and remaining advisor warnings need review without weakening role boundaries.
- Backup/restore rehearsal, repository access review and operational acceptance tests remain required before production launch.

## Next implementation milestones
1. Complete authenticated browser acceptance tests for booking, transfer and initial collection.
2. Reconcile the current-day dispatch gaps and the workbook hotel/transfer-group conflicts.
3. Finish role-by-role RLS review, enable leaked-password protection, and verify change-request approval boundaries.
4. Test invoice consolidation, multi-currency receipts, cash handovers, reversals and audit trails with controlled test data.
5. Complete backup and restore rehearsal.
6. Configure WhatsApp Business API/webhook only after provider credentials and business setup are available.

## Ownership and cost guardrails
- The owner remains the sole final authority for sensitive access, paid plans and domain purchases.
- No paid subscription or domain purchase was made.
- Do not claim zero defects or production readiness. Reliability depends on architecture, controls, reconciliation, backups and staged testing.
