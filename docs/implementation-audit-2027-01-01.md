# SHARM CRUISE — verified implementation and remaining work

Audit date: 2027-01-01

## Integrated against current main
- The working branch is based on the latest `main` at the time it was created, not the older Claude review branch.
- Booking UI calls the database RPC `create_booking_atomic` rather than issuing independent booking, transfer and payment inserts.
- The form locks during save to prevent repeat submissions and restores the button after a failed request.
- Customer reminder language is persisted as `ar`, `en`, `ru`, or `it`.
- Customer name is not populated in the booking display projection; the client record remains available in the client module.
- RPC authorization uses `IS DISTINCT FROM 'manager'` so a missing role cannot pass the manager check. Negative collections and unsupported/missing payment currencies are rejected.

## Live database changes verified
- Added `bookings.customer_language` with a four-language constraint.
- Updated `create_booking_atomic(jsonb)` with manager authorization, required trip/boat checks, passenger validation, currency validation, and atomic booking + transfer + optional collection creation.
- Ran a manager-context database smoke test with a temporary 2099 booking and collection inside a rolled-back transaction; the RPC succeeded and the test confirmed zero test trips, bookings, transfers or payments persisted.
- Ran a non-manager authorization test with a user profile lacking manager role; the RPC rejected the request before any booking writes.
- Added covering indexes for nine previously unindexed foreign keys, plus the traffic staging matched-booking reference.
- Registered the four migrations with Supabase migration history; the pickup-time reconciliation is also registered as a separate migration.
- Rewrote RLS expressions that call `current_staff_role()` to use a scalar subquery, preserving the existing authorization predicate while allowing statement-level evaluation.

## 31-Dec-2026 traffic workbook
- 22 source rows remain in protected staging; 20 are matched to 10 existing live bookings.
- Restored five missing pickup times (bookings SC-12, SC-13, SC-20, SC-23 and SC-24) from uniquely matched source values. Left NAAMA VIEW and the two MARINE bookings blank because the workbook did not provide an unambiguous time.
- The two source sheets are alternate versions, not two sets of new bookings.
- Two rows have a hotel conflict: the HADABA version links to existing booking SC-24; the DIVE INN version remains unresolved.
- No new bookings were imported from the workbook. The batch remains `needs_reconciliation` until the hotel and the five-versus-three transfer-group difference are resolved.

## Current operational database snapshot
- 16 bookings, 2 trips, 3 boats, 10 offices and 14 hotels.
- 0 transfer rows, 0 invoices and 0 payments at audit time.
- The existing bookings are preserved; no synthetic transfers or financial entries were created to make dashboards look populated.

## Remaining acceptance work
1. Complete a real authenticated UI booking test and verify booking, transfer and optional collection appear together.
2. Reconcile historical bookings and their missing pickup times before creating their transfer rows.
3. Review the remaining RLS multiple-permissive-policy findings; do not weaken role boundaries just to silence a performance warning.
4. Enable leaked-password protection in Supabase Auth settings.
5. Resolve the 31-Dec hotel conflict and transfer-group discrepancy before importing any workbook rows.
6. Configure WhatsApp Business API/webhook before claiming automatic group ingestion; current intake is a controlled/manual review workflow.
7. Confirm repository privacy, deployment ownership, backup and restore process before production launch.

## Safety and ownership
- No paid plan, domain purchase, production deployment, or import of ambiguous source rows was initiated.
- Do not claim zero defects. Reliability depends on staged tests, role enforcement, reconciliation, backups and restore drills.
