# SHARM CRUISE — Import review
## Trip: SANTORINI · 31 December 2026

**Source:** `SHARM CRUISE 31-12-2026.xlsx`, worksheet `SANTORINI`.

## Verified passenger totals
| Metric | Count |
|---|---:|
| Booking rows | 13 |
| Adults | 34 |
| Children | 4 |
| Infants | 2 |
| Total passengers | 40 |

## Review flags
- 3 rows have no source booking number (source rows 13–15).
- 9 rows have no amount entered.
- 1 amount is written as `20` with no currency marker; currency remains unknown.
- 8 rows have no pickup time.
- Explicit USD values are 50 + 40 + 40 = **130 USD**. This is not treated as collected cash.

## Safety / execution status
- Data has been staged on branch `staging/import-2026-12-31-santorini`.
- No production database write was made.
- No existing booking was updated or deleted.
- No payment or collection was created.
- The JSON file preserves source row numbers and review flags so a later import can deduplicate safely and require manual review of incomplete rows.

**Why this is staged rather than marked imported:** the repository README identifies the current HTML app as a browser prototype using local demo data, not a connected central PostgreSQL database or authenticated server API. A staged import file is therefore not proof of a live operational import.
