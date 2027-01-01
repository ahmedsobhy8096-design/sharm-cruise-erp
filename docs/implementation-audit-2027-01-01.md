# SHARM CRUISE — verified implementation and remaining work

Audit date: 2027-01-01

## Integrated into current main
- The current implementation was merged into `main`; the stale Claude review branch is superseded.
- Booking UI calls `create_booking_atomic` instead of issuing separate booking, transfer and payment inserts.
- The form validates before locking, prevents repeat submissions during save, and restores the button after failure.
- Customer reminder language is persisted as `ar`, `en`, `ru` or `it`.
- Customer name is omitted from the booking display projection; the client record remains available in the client module.
- RPC authorization uses `IS DISTINCT FROM 'manager'`, so a missing role cannot pass the manager check. Passenger, language, amount and currency validation run in the database.
- The trip is created inside the RPC, so the trip, booking, transfer and optional initial collection share one transaction.

## Live database changes verified
- Added `bookings.customer_language` with a four-language constraint.
- Updated `create_booking_atomic(jsonb)` with manager authorization, required trip/boat checks, passenger validation, currency validation, and atomic trip + booking + transfer + optional collection creation.
- Manager-context RPC smoke test passed inside a rolled-back transaction; no test records persisted.
- Non-manager authorization test was rejected before booking writes.
- Added 10 foreign-key indexes and verified they are present.
- Registered five migrations: atomic booking workflow, FK indexes, traffic staging reconciliation, RLS optimization and pickup-time restoration.
- Rewrote RLS expressions that call `current_staff_role()` to use scalar subqueries while preserving their predicates.

## 31-Dec-2026 traffic workbook
- 22 source rows remain in protected staging; 20 are matched to existing bookings.
- Restored five missing pickup times from uniquely matched source values: SC-12, SC-13, SC-20, SC-23 and SC-24.
- The source sheets are alternate versions, not two sets of new bookings.
- The DIVE INN / HADABA hotel conflict remains unresolved; the HADABA version links to existing booking SC-24.
- The transfer-group discrepancy also remains unresolved.
- No new bookings were imported. The batch remains in reconciliation status.

## Operational data checks
- No orphan bookings, duplicate booking numbers, negative payments, orphan invoice items or boat-capacity overages were found.
- The database contains 16 bookings, 2 trips, 3 boats, 10 offices and 14 hotels at the time of this audit.
- There are no invoice or payment rows yet; no historical financial entries were fabricated.
- Two active bookings for the current-day trip have no transfer rows; one of them also has no pickup time. These are dispatch exceptions requiring source/operator confirmation, not safe candidates for guessed data entry.
- Historical bookings have not been backfilled with synthetic transfer rows.

## Deployment verification
- Merge commit: `4888dbd544c60b0f36f962725095460fe49fa935`.
- GitHub Actions source/database validation completed successfully.
- GitHub Pages deployment completed successfully; the workflow log reported `https://ahmedsobhy8096-design.github.io/sharm-cruise-erp/`.
- The deployed URL is published, but authenticated sign-in and a real browser booking round-trip have not yet been tested.

## Remaining acceptance work
1. Complete a real authenticated UI booking test and verify booking, transfer and optional collection appear together.
2. Reconcile current-day dispatch exceptions against actual pickup instructions.
3. Review multiple-permissive RLS policy findings without weakening manager/accounts role boundaries.
4. Enable leaked-password protection in Supabase Auth settings.
5. Resolve the workbook hotel conflict and transfer-group discrepancy before importing rows.
6. Configure WhatsApp Business API/provider/webhook before claiming automatic group ingestion; click-to-chat remains user initiated.
7. Complete backup/restore testing and repository access review before production launch.

## Safety and ownership
- No paid plan, domain purchase or import of ambiguous source rows was initiated.
- Do not claim zero defects. Reliability depends on staged tests, role enforcement, reconciliation, backups and restore drills.
