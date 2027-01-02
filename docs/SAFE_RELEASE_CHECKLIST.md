# SHARM CRUISE — Safe release checklist

## Automated check
- Run `npm run verify` to parse every inline JavaScript block in `index.html` with Node.js.
- GitHub Actions runs the same syntax check for integration pushes and pull requests targeting `main`.

## Before production database changes
1. Confirm the target Supabase project and environment.
2. Export a fresh database backup and verify that it can be read.
3. Reconcile booking counts, currencies, office balances, and passenger totals.
4. Apply migrations in a disposable staging project first.
5. Run application and database scenarios against staging.
6. Obtain explicit owner approval before production migration.
7. Keep a documented rollback and restore plan.

## Limitations
- Syntax validation does not prove Supabase credentials, RLS policies, RPC authorization, or concurrent database operations work.
- This workflow executes no database migrations.
- Authentication, role permissions, booking idempotency, dispatch capacity, and financial workflows still need dedicated regression and staging tests before release.
- Review the interface manually on mobile and desktop.

A green workflow is necessary but not sufficient for production use.
