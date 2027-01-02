# SHARM CRUISE ERP

SHARM CRUISE dinner-cruise operations ERP prototype.

## Current architecture
- `index.html` — current single-page browser application.
- Supabase project — central data store and authentication. Browser code uses the publishable key only; never put a service-role or secret key in this repository.
- `database/` and `supabase/migrations/` — SQL reference and migration files. **Do not run these against production without a verified backup, review, test environment, and explicit owner approval.**
- `docs/` — API, operations, and implementation notes.

## Security status and limitations
- The public sign-up control is hidden in the UI. This is only a client-side restriction; disable public sign-ups in Supabase Auth settings as well. New staff should be provisioned or approved by the manager.
- The application still has a legacy localStorage compatibility layer. Existing browser data is preserved; it must be exported, reconciled, backed up, and migrated to Supabase before the legacy storage code is removed.
- Do not treat browser-side role checks as authorization. Enforce every permission in Supabase RLS and privileged database functions.
- The repository should be private before operational use. Git history containing personal data must be purged separately; deleting a file from the latest tree is not sufficient.
- Leaked-password protection must be enabled in Supabase Auth settings and verified there.
- Backups and a restore drill are required before production changes.

## Development checks
Run the inline JavaScript syntax check with:

```sh
node scripts/check-inline-js.mjs
```

GitHub Actions runs this check on pushes and pull requests.

## Operational readiness
This is not yet certified as production-ready. Booking and accounting workflows require browser-level tests against a separate test Supabase project. Never run test bookings against the live database.
