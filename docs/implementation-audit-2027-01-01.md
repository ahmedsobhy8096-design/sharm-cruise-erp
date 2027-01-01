# SHARM CRUISE — implementation audit (1 Jan 2027)

## Executed in this cycle
- Updated the working branch `work/claude-zip-review-20270101` so booking creation calls the database RPC `create_booking_atomic` instead of issuing separate browser-side inserts for booking, transfer and payment.
- Added a submit lock to the booking form to stop a second click while the first save is pending; the button is restored if the save fails.
- Persisted the selected WhatsApp language (`ar/en/ru/it`) on the booking and read it back for reminders.
- Added the additive database column `bookings.customer_language` and updated `create_booking_atomic(jsonb)` in the live Supabase project.
- Verified the column exists, the RPC definition includes the language field, and the updated HTML JavaScript parses successfully.

## Verified live foundation
- Supabase project `sharm-cruise` is active and healthy in EU Central.
- The database has 16 bookings, 2 trips, 3 boats, 10 offices and 14 hotels.
- Current counts at audit time: 0 transfer rows, 0 invoices and 0 payments.
- The 31-Dec-2026 workbook is staged as 22 rows in protected staging tables. It is not imported into live bookings; the source workbook contains unresolved hotel/transfer grouping differences. Do not auto-import until reconciled.

## Remaining blockers / not claimed as complete
- Existing 16 bookings have no transfer rows; pickup time is missing from many records. Historical/ambiguous rows must be reconciled before creating operational transfer allocations.
- The current account has not completed a live authenticated UI booking round-trip test; the SQL function and UI syntax were verified, but a real booking was not created as a test.
- The database advisors report: leaked-password protection disabled; two RLS-protected traffic staging tables have no policies (intentional isolation, but must be reviewed); nine foreign keys without covering indexes; several RLS policy performance warnings.
- WhatsApp Inbox is manual entry/review; automatic group ingestion still needs an approved WhatsApp Business API provider and webhook.
- Private repository visibility, auth signup lock-down, backups/restore, full role matrix and end-to-end tests still require completion.

## Operating rules retained
- Keep SHARM CRUISE independent from Liberty Catamaran.
- Keep currencies separate unless an approved FX rate is recorded.
- Keep the 5,000 EGP pier authority fee separate from office collections and boat/crew rental costs.
- Booking creation must atomically create its transfer and optional collection.
- Cash handover approval, reversal receipts, audit trail, role controls and five-day pending financial edit window remain in force.
- Do not import ambiguous workbook rows or expose client data in GitHub.
