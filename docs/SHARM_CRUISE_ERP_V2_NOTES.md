# SHARM CRUISE ERP — V2 implementation notes

Audit date: 2027-01-01

## Implemented and verified
- Arabic RTL responsive operations interface with Supabase Auth and central Supabase data loading.
- Booking-level pickup time, WhatsApp phone and explicit reminder language selection.
- Prefilled WhatsApp reminders in Arabic, English, Russian and Italian; click-to-chat still requires a human to press Send.
- Booking display omits customer name while client records remain available in the client module.
- Atomic booking RPC creates booking, planned transfer and optional collection together.
- Duplicate-submit lock prevents rapid repeat saves; database duplicate guard remains active.
- Multi-currency financial values are kept separate.
- Central finance, cash handover, inventory and WhatsApp intake foundations are present.
- Five missing pickup times were restored from unique, matched 31-Dec workbook values.
- The workbook remains in protected staging; unresolved hotel and transfer-group differences are not auto-imported.
- Migration history records the latest schema changes and a rollback-only manager-context booking smoke test passed.

## Remaining acceptance and production work
1. Complete a real authenticated browser booking round-trip, including a no-collection case and a collection case.
2. Reconcile historical bookings with no pickup time; create transfer allocations only when operationally justified.
3. Review multiple-permissive-policy and auth-initplan advisor warnings without weakening the role model.
4. Enable leaked-password protection in Supabase Auth.
5. Resolve the DIVE INN/HADABA conflict and the five-versus-three transfer-group difference in the workbook.
6. Connect a WhatsApp Business API provider and webhook for automatic group intake; manual intake is not automatic integration.
7. Verify repository privacy, deployment ownership, backups and a tested restore path before production use.
8. Run staged user acceptance tests for booking, transfers, invoicing, collections, handovers, reversals, reports and role permissions.

## Operating constraints
- No paid subscription or domain purchase without owner approval.
- Keep SHARM CRUISE independent from Liberty Catamaran.
- Do not invent pickup times, drivers, vehicles, completed transfer statuses or missing financial values.
- Preserve source data and audit trails; do not claim zero defects.
