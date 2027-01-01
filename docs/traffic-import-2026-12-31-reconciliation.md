# Traffic import reconciliation — 31 December 2026

Source: `SHARM CRUISE  traffic 31-12-2026.xlsx`

## Verified from the workbook
- The active candidate sheets are `DINNER .` and `Sheet2`. The `DINNER` sheet is an empty template; `Sheet1` and `ورقة1` are empty.
- Both candidate sheets contain 11 booking rows and sum to 34 passengers when ADL + CHD + INF are counted.
- `DINNER .` is arranged in 5 transfer groups with passenger subtotals 6, 8, 8, 10 and 2.
- `Sheet2` is arranged in 3 transfer groups with passenger subtotals 6, 14 and 14.
- The candidate sheets are not identical. The 2-passenger ROYAL SHARM / ITA row is recorded as `DIVE INN` in `DINNER .` and `HADABA` in `Sheet2`.
- Transfer grouping and driver/route annotations differ. In `DINNER .`, some driver-column cells also contain route direction and transfer-cost notes; these must not be treated as driver names.
- Payment cells are blank in the listed booking rows. No collection amount or currency can be inferred from this workbook.

## Import decision
Do not create production bookings from either sheet yet. Preserve the raw source rows and require owner reconciliation of:
1. The ROYAL SHARM hotel: DIVE INN or HADABA.
2. Which transfer grouping is authoritative: 5 groups or 3 groups.
3. Driver names versus route-direction and transfer-cost annotations.
4. Missing pickup times and payment details.

## Implementation
An additive database staging layer was added:
- `traffic_import_batches` records the source file, trip date and sheet-level totals.
- `traffic_import_rows` preserves source sheet/row and raw JSON payload with review status.
- RLS is enabled and no client-facing policies are granted yet. The staging layer is intentionally not exposed to ordinary app users.
- No existing live booking, trip, invoice, collection or transfer records are modified by this migration.
