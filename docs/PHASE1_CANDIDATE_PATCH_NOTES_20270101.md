# SHARM CRUISE ERP — Phase 1 candidate patch notes

Date: 2027-01-01

This note records a locally prepared candidate based on `sharm-cruise-new-repo.zip`. It does **not** replace the production app and is not merged into `main`.

## Changes prepared in the candidate ZIP

1. The global submit guard now permits the `operations` role to reach the WhatsApp inbox form handler. Other form handlers retain their own role checks; marketing remains read-only.
2. WhatsApp intake approval no longer silently assigns `db.boats[0]`. The reviewer must select a specific active boat, and the client checks that the passenger count does not exceed the boat's licensed capacity.
3. The selected boat ID is stored in the intake case `extraction_data` JSON field for the approval step.
4. The settings screen no longer presents a local-only pier-fee editor as if it were a central setting. It displays the agreed 5,000 EGP per boat per trip as read-only in this candidate.
5. The settings screen labels JSON export as an export of currently loaded data, not a complete database backup, and disables local import/reset controls while connected to the central database.

## Validation performed

- `node --check app1.js` passed.
- Static assertions passed for role guard, explicit boat selection, removal of first-boat fallback, capacity check, selected-boat persistence, and central-mode settings safeguards.
- The candidate ZIP retains the original six-file root layout.

## Known remaining blocker

WhatsApp approval in the candidate still uses multiple independent database requests (trip, booking, transfer, optional payment, then intake-case update). It is **not yet transaction-atomic** and must not be treated as production-safe until replaced with a database RPC that locks the intake case and creates all related records in one transaction with idempotency.

## Safety boundary

No production database rows, schema, Supabase settings, or `main` branch were changed by this candidate preparation. The ZIP is a review artifact only and needs integration and end-to-end testing before deployment.
