# SHARM CRUISE ERP — V2 implementation notes

## Verified foundation
- GitHub repository: `ahmedsobhy8096-design/sharm-cruise-erp`, default branch `main`.
- Supabase project `sharm-cruise` is active and healthy in EU Central.
- Existing database has 16 bookings, 2 trips, 10 offices, 14 hotels and 3 boats before any traffic import.
- The HTML app contains Supabase authentication setup, but its operational demo data and booking screens still use browser `localStorage`. Login is not proof that booking/transfer/accounting data is centrally persisted.
- The app must not be treated as production-ready until the operational screens are connected to the database and server-side authorization is verified.

## Delivered
- Premium SHARM CRUISE command-deck UI, mobile layout and yacht icon assets.
- Booking-level WhatsApp phone, language and pickup time.
- Prefilled WhatsApp reminders in Arabic, English, Russian and Italian; the user must still press Send.
- JSON backup export/import for the local prototype.
- Currency-separated financial summaries.
- Supabase project and foundational schema with seeded reference data.
- Database safeguards/migrations for booking duplicates, pickup time, profile audit trigger, invoice/cashbox workflow and capacity checks (each migration still needs scenario testing).
- Secure traffic-import staging tables and the 31-Dec-2026 workbook review batch.

## 31-Dec-2026 traffic import status
- Two candidate sheets, `DINNER .` and `Sheet2`, each contain 11 booking rows and 34 passengers.
- 22 booking source rows have been staged in Supabase; no live booking rows were created from this workbook.
- Two rows are flagged as a conflict: ROYAL SHARM / ITA / 2 pax is `DIVE INN` in `DINNER .` and `HADABA` in `Sheet2`.
- Transfer grouping differs (5 groups versus 3); driver/route/price annotations need review.
- Payment cells are blank; no collection or currency is inferred.
- Raw booking rows are held in RLS-protected staging tables, with no client-facing policies.

## Not production-ready
- Operational screens still use localStorage; no complete central data flow exists yet.
- Supabase auth is present, but role enforcement must be tested end-to-end with RLS and server-side policies.
- Invoice, refund, cash handover, transfer allocation and capacity workflows need integration tests against the live database.
- WhatsApp Business API/provider and delivery webhooks are not connected.
- Demo/local data must be reviewed before operational use.
- Repository visibility is currently **public**. The owner should switch it to **private** in GitHub Settings; this connector can read/write source files but does not expose a repository-visibility action.

## Next implementation milestones
1. Resolve the two traffic-sheet conflicts and approve the authoritative transfer grouping.
2. Build the authenticated data-access layer and replace localStorage as the operational source of truth.
3. Connect bookings, clients, trips, boat assignments, transfers, invoices, collections and cash handovers to Supabase with server-side role enforcement.
4. Test atomic capacity, invoice, collection, refund and cash-handover scenarios.
5. Add backups/restore and operational acceptance tests.
6. Integrate WhatsApp Business provider and delivery status webhooks.
