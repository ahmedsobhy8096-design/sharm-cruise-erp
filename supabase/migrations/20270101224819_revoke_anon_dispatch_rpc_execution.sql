-- Prevent unauthenticated callers from invoking privileged dispatch suggestion RPCs.
-- The functions retain their authenticated role checks and remain executable by signed-in staff.
revoke execute on function public.create_dispatch_route_suggestion(uuid, uuid, uuid[], jsonb, integer, integer, integer, integer, text) from anon;
revoke execute on function public.create_multi_vehicle_dispatch_suggestions(uuid, jsonb) from anon;
revoke execute on function public.create_multi_vehicle_round_trip_dispatch_suggestions(uuid, jsonb) from anon;
