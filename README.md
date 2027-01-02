# SHARM CRUISE ERP

Initial source package for the SHARM CRUISE dinner-cruise operations ERP.

## Contents
- `index.html` — standalone browser prototype (including WhatsApp inbox review UI).
- `database/SHARM_CRUISE_database_schema_v1.sql` — PostgreSQL foundation schema.
- `database/SHARM_CRUISE_whatsapp_inbox_migration_v1.sql` — optional WhatsApp inbox migration; apply only after reviewing and testing the base schema.
- `docs/SHARM_CRUISE_api_contract_v1.yaml` — draft API contract.
- `docs/SHARM_CRUISE_ERP_V2_NOTES.md` — implementation status and next milestones.

## Important status
This is a development/prototype package, not a production-ready system. The HTML prototype stores demo data locally in the browser. It is not connected to a central PostgreSQL database or authenticated server API. Review and remove demo data before operational use. Do not apply SQL migrations to a production database without review, backups, and testing.
