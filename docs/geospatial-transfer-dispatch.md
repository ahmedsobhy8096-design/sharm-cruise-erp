# SHARM CRUISE — Geospatial Transfer Dispatch

## Status
The geospatial foundation and multi-vehicle dispatch migrations are recorded in the primary Supabase project through `round_trip_dispatch_route_suggestions`. A corrective migration `20270102070000_remove_fixed_return_departure_time` is now present on the Git branch. It redefines the round-trip RPC without the fixed-time column reference. It is **not applied** to the database. No separate Supabase development branch is currently listed, so do not apply it to the primary database as a test. The previously applied round-trip RPC migration contains a `scheduled_departure_time` insert reference that is not part of the geospatial foundation schema; until the corrective migration is safely applied, saving round-trip suggestions may fail at the return-plan insert.

## Existing data model reused
- `hotels`: hotel name, area and pickup notes; nullable latitude/longitude, geocoding status/source and verification timestamp.
- `vehicles`: existing fleet records remain user-managed and can be added/activated at any time; optional driver details and notes were added.
- `transfers`: booking-to-vehicle assignment remains the operational record; route plan and stop-sequence fields were added.
- `dispatch_route_plans`: stores a versioned route proposal/snapshot per trip, vehicle and leg, including ordered stops, geometry, distance, ETA, passenger/capacity snapshot and warnings. Return departure time is not a stored field.

## Dispatch rules
1. Only active vehicles are candidates. Never assume a fixed fleet or create vehicle records automatically.
2. Passenger count on a vehicle must not exceed its current operating capacity. Missing capacity is a blocking review item, not an assumed value.
3. Cluster bookings by verified hotel coordinates, road proximity and vehicle capacity. Pickup time is optional booking information and must not determine vehicle allocation or hotel visit order.
4. Prefer continuous road direction and low backtracking. Detect route reversals/U-turn risk from road-network legs; do not use straight-line distance as an ETA.
5. Preserve each booking's pickup time as reference information only, along with its passenger mix. Do not merge or alter bookings to make a route fit.
6. Produce a suggested plan first. A manager/operations user reviews and approves before assignments are treated as final.
7. Preserve manual edits and record route provider, algorithm version, warnings and the approved route snapshot.

## Mapping and provider plan
- Map display can use OpenStreetMap tiles and Leaflet for the first no-billing prototype.
- Road routing can use a replaceable provider adapter. Google Maps Routes API can be enabled later with a server-side API key and budget controls; no Google key, paid service or billing change is created by these migrations.
- Google Earth is useful for visual inspection/KML export, but road-distance and ETA calculations must come from a road-routing engine.
- Hotel coordinates must be geocoded as candidates and manually verified before they affect automatic dispatch. Name-only matches must never be silently accepted.

## Route and save behavior
- The dispatcher supports selecting active vehicles that the user has entered; it does not assume a fixed fleet.
- Each vehicle gets its own outbound route and return route. Pickup time does not control vehicle allocation or stop order. The outbound OSRM Trip request optimizes the hotel sequence by road network and fixes Watanya Marina as the destination; the return route starts at the marina and visits the same vehicle's passenger hotels in reverse order.
- Return departure time is **not hard-coded in the system**. Drivers receive the trip timing through the established operations/driver communication process; the route plan only describes the return route from Watanya Marina to the same vehicle's passenger hotels. Do not add a fixed return departure time unless operations explicitly requests one for a particular trip.
- The multi-vehicle round-trip RPC calls the outbound saver and then inserts return plans within the same PostgreSQL function invocation. With an uncaught exception, PostgreSQL rolls back the statement transaction, including the outbound writes; therefore the function is transactionally atomic at the database-call level. This has not yet been proven by an executed rollback test in an isolated database.
- OSRM output is a public-service estimate and must be reviewed; it is not a guaranteed dispatch ETA or production SLA.
- Photon marina matching must be reviewed before the matched coordinates are treated as verified. Do not silently accept an ambiguous match.
- No live route-save scenario has been run with real verified hotel coordinates and active fleet data. Do not claim live operational validation.

## Verification still required
1. Create or obtain an approved isolated Supabase development database/branch without incurring an unapproved subscription or cost.
2. Apply `20270102070000_remove_fixed_return_departure_time` there and verify the round-trip function no longer references `scheduled_departure_time`.
3. Run rollback tests with disposable test data, including a deliberately invalid return leg after outbound creation; verify no outbound or return plan or transfer rows remain.
4. Verify the marina coordinate match manually.
5. Test capacity, duplicate bookings, inactive vehicles, missing/unverified hotel coordinates, geographic hotel ordering and return stop sequence.
6. Confirm saved return plans display the return leg clearly without imposing a fixed departure time.
7. Do not merge or deploy to production without the user's explicit approval.
