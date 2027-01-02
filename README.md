# SHARM CRUISE ERP

SHARM CRUISE is a browser-based operations ERP prototype for the dinner-cruise business.

## Current architecture

- `index.html` — Arabic RTL web application, published through GitHub Pages.
- Supabase — central PostgreSQL database and authentication used by the current UI.
- `supabase/migrations/` — database migrations for bookings, boats, transfers, finance, audit, WhatsApp intake, dispatch planning, and related controls.
- `tests/` — automated JavaScript contract and dispatch-allocation regression tests.
- `scripts/check-inline-js.py` — inline browser JavaScript syntax validation.
- `docs/` — API contract and implementation notes.

The browser UI uses the Supabase publishable key. This key is intended for browser use; authorization must be enforced by Supabase Auth, Row Level Security, and server-side database functions. Never place a Supabase secret or service-role key in browser code.

## Verification currently in CI

The GitHub Actions workflows currently:
- Check inline JavaScript syntax.
- Run the Node.js regression test suite.
- Validate the database schema and WhatsApp migration against a disposable PostgreSQL service.
- Deploy the static web application to GitHub Pages.

A successful CI run confirms those automated checks only. It does not replace browser-based user acceptance testing, real-account permission testing, backup/restore testing, or operational reconciliation.

## Current readiness

**Advanced prototype — not approved for production operations yet.**

The current UI is connected to a central Supabase project, and the database contains the migrated application schema. However, production readiness still requires:
- Complete end-to-end tests using dedicated test accounts for manager, accounts, operations, and marketing roles.
- Review of all RLS policies and privileged RPC functions, including the current Supabase security-advisor warnings.
- Enabling leaked-password protection in Supabase Auth.
- Verification of the WhatsApp webhook secret and provider configuration, and end-to-end delivery testing.
- Browser testing of booking, boat capacity, transfer, invoice, collection, cash handover, external handoff, and print workflows.
- Backup and restore rehearsal, audit review, and user acceptance testing.
- Confirmation that all operational data and demo/local browser state are reconciled before staff use.

## Safety

- Do not use the system as the sole operational record until the above checks are complete.
- Do not apply migrations to production without review, backup, and a tested rollout plan.
- Do not expose service-role keys, passwords, webhook tokens, customer phone lists, or other private operational data in this repository.
- Keep the project on free services during the trial; do not purchase a subscription or domain without explicit approval.
