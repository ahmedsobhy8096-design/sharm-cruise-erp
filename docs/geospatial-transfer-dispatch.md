# SHARM CRUISE — Geospatial Transfer Dispatch

## Current implementation status
The geospatial database foundation is applied to the primary Supabase project. The return-route function has been corrected: it does not store or impose a fixed return departure time. The current round-trip save function creates outbound and return suggestions atomically.

The dispatcher now:
- Shows only hotels whose coordinates have been explicitly marked `verified` on the operational map.
- Searches Photon / OpenStreetMap for candidate hotel locations. Search results are suggestions only; they are not written as verified coordinates. A manager must select a candidate, inspect it on the map, and explicitly confirm it in the hotel-location form.
- Requires a valid vehicle capacity (1–100) before a vehicle can be added to the active fleet.
- Uses only active vehicles entered by the user. No fixed fleet is assumed and no vehicle is created by dispatch.
- Uses the road-network result to retain the optimized outbound hotel stop order and stores the reverse order for the return leg.
- Cancels stale, unapproved suggestions for the same trip and vehicle when a new suggestion is saved.
- Creates separate `outbound` and `return` transfer assignment rows for each booking, both initially `planned`. The return row uses the reverse hotel sequence and has no invented pickup time.
- Provides an explicit approval action. Approval rechecks both legs, booking status, verified hotel coordinates, active vehicle and current capacity, existing assigned passenger load, passenger totals, booking pairing, route stop order and duplicate active assignments. It approves the paired outbound and return plans and moves both sets of transfer records from `planned` to `assigned` in one database transaction. It does not send driver messages automatically.
- Capacity includes adults, children, infants and complimentary passengers. It is counted once per passenger for a vehicle's outbound load; return rows are not double-counted against the same vehicle capacity. The database trigger requires each return row to match an existing outbound assignment for the same booking, vehicle and passenger count.

## Database safeguards applied
- The round-trip saver has no `scheduled_departure_time` reference and imposes no fixed return time.
- The route saver accepts and validates the ordered hotel IDs produced by the road-routing response; it no longer derives stop order from booking insertion order.
- Stale suggestions are marked cancelled before replacement.
- Route approval is restricted to authenticated manager/operations users; anonymous execution is revoked.
- Capacity and booking state are rechecked at save and approval time.
- The active-assignment uniqueness guard is direction-aware, so one booking may have one outbound and one return row on the same vehicle without permitting duplicate rows for the same direction.

## Current data readiness
At the latest live database check (2027-01-02), the primary database contained 152 hotel records, 15 with coordinates, zero with `geocode_status='verified'`, and zero vehicle records. It also contained 10 offices, 2 trips, zero bookings, zero transfers, zero payments, and 2 operational expense records. No live route-save or approval test can be run until hotel coordinates are reviewed and verified and at least one real vehicle with a recorded capacity is entered. Do not create sample operational records to make the test appear complete. This is a data-readiness limitation, not a reason to invent locations or fleet records.

## Mapping and routing providers
- OpenStreetMap tiles and Leaflet provide the map display.
- Photon provides candidate hotel search. Its name-match score is only a filtering aid, not proof that a result is the correct hotel.
- OSRM public routing provides estimated road routes, distance and duration. It is a public service estimate, not a production SLA.
- No Google Maps API key, paid routing service, subscription, domain purchase or billing change has been created.

## Branch and deployment status
The geospatial implementation has been ported to `feature/geospatial-transfer-dispatch-integrated`, created directly from the current `main` head. It is 28 commits ahead and 0 behind at the latest comparison, and GitHub reports the draft PR as mergeable. Draft PR #6 is open for review; it has not been merged or deployed to the main GitHub Pages app. The earlier diverged draft PR #5 was closed without merging. Do not claim the live app contains this dispatcher until PR #6 is reviewed, merged, and deployment succeeds.

## Remaining verification
1. Reconcile the feature branch with main without losing the latest booking, finance, security and fleet changes.
2. Re-run the repository validation workflow after the latest candidate-map link correction. The latest observed validation run for the integrated feature branch completed successfully (GitHub Actions run 53237436453). This confirms the checks in that workflow only; it does not replace live end-to-end scenario testing.
3. Search hotel candidates and manually verify each hotel on a map; do not automatically promote Photon matches to verified.
4. Add the user's actual vehicles and capacities; do not create sample vehicles in production.
5. Run an end-to-end route preview and save test with real confirmed bookings and verified hotel locations.
6. Verify route stop order, return sequence, capacity rejection, stale-suggestion cancellation and explicit approval using disposable test records in an isolated environment when one is available.
7. Keep driver messaging separate from route approval until the user explicitly enables and tests it.
8. Verify that each booking has exactly one outbound and one return assignment after a successful approval, and that capacity totals count each passenger once.
