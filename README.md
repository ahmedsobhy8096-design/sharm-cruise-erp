# SHARM CRUISE ERP

SHARM CRUISE dinner-cruise booking, operations and accounting system.

## Source
- `index.html` — mobile-first browser application and current UI prototype.
- `icon-v2.svg` — current app icon.
- `database/` — PostgreSQL schema, safeguards, workflow migrations and traffic import staging scripts.
- `docs/` — API contract, implementation status and traffic reconciliation notes.
- `supabase/migrations/` — Supabase migration history.

## Current deployment/data status
The Supabase project is provisioned and active, and the UI includes Supabase authentication. However, the current operational UI still reads/writes demo and operational screen state through browser `localStorage`; it is **not yet fully connected** to Supabase as the central source of truth. Do not use it as the production booking/accounting ledger until the data-access integration, RLS/role checks, workflow tests and backup/restore checks are complete.

The 31-Dec-2026 traffic workbook has been staged for reconciliation only. Its 22 candidate booking rows are preserved in protected staging tables; no production bookings were created because the sheets conflict on one hotel and on transfer grouping.

## Security
The repository is currently public. Switch it to private in GitHub repository Settings before placing any non-public business material in it. Never commit service-role keys, passwords, or other secrets. The browser publishable Supabase key is not a service-role secret; all access still depends on correct RLS policies.

## Current work
See [V2 implementation notes](docs/SHARM_CRUISE_ERP_V2_NOTES.md) and [31-Dec-2026 traffic reconciliation](docs/traffic-import-2026-12-31-reconciliation.md).
