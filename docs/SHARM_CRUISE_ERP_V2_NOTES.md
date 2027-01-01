# SHARM CRUISE ERP — V2 implementation notes

## Delivered in this step
- Rebased the prototype on the fuller 23 KB source file, not the truncated duplicate.
- Added booking-level WhatsApp phone, language and pickup time.
- Added a reusable prefilled WhatsApp reminder in Arabic, English, Russian and Italian.
- Language is explicitly selected per booking; phone country code is not treated as authoritative.
- WhatsApp action opens the WhatsApp click-to-chat URL. It does not send automatically.
- Added JSON backup export/import for local prototype data.
- Changed dashboard/report financial summaries to keep currencies separate and avoid adding unlike currencies.
- Kept the existing boat, transfer, collection and expense screens.

## Not production-ready yet
- Data still lives in browser localStorage on one device.
- No central PostgreSQL server has been provisioned or connected.
- No real login, server-side role enforcement, approval workflow, immutable audit service, or concurrent capacity locking.
- WhatsApp Business API/provider is not connected; click-to-chat requires a user to press Send.
- Demo seed data must be reviewed/deleted before operational use.
- The SQL schema is a foundation and still needs migration testing, application API endpoints, authorization and transaction logic.

## Next implementation milestones
1. Provision managed PostgreSQL and apply tested migrations.
2. Build authenticated API endpoints and enforce roles/approvals server-side.
3. Connect this UI to the API; remove localStorage as the operational source of truth.
4. Implement booking-to-trip/boat/transfer/invoice workflows with transactional validation.
5. Add manual external handoff selection with partial quantities.
6. Integrate WhatsApp Business provider and delivery status webhooks.
7. Run scenario-based tests, backups/restore tests and user acceptance testing.
