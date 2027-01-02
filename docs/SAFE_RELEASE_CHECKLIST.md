# SHARM CRUISE — Safe release checklist

This checklist separates browser-code verification from live-data and database work.

## Automated checks
- Run `npm run check:syntax` to parse every inline JavaScript block in `index.html`.
- Run `npm test` to execute the booking/authentication contract and transfer allocation tests.
- GitHub Actions runs both checks for pull requests targeting `main`.

## Before any production data migration
1. Confirm the target Supabase project and environment.
2. Export a fresh database backup and verify that the backup can be read.
3. Export browser-local data from every device that may contain bookings.
4. Reconcile booking counts, currencies, office balances, and passenger totals.
5. Apply migrations only in a disposable staging project first.
6. Run the migration and application scenario tests against staging.
7. Obtain explicit owner approval before production migration.
8. Keep a documented rollback and restore plan.

## Current limitations
- The browser application still has local-storage prototype paths; this CI setup does not migrate them to PostgreSQL.
- CI validates syntax and existing regression contracts; it does not prove that Supabase policies, credentials, live RPCs, or concurrent database operations work.
- No database migration is executed by this workflow.
- Visual layout still requires manual review on a narrow mobile viewport and a desktop viewport.

## Release rule
A passing CI run is necessary but not sufficient for production use. Do not treat a green workflow as proof that live authentication, authorization, backups, or data migration are complete.
