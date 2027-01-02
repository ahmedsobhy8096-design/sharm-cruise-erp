-- Trigger functions are invoked by PostgreSQL triggers and must not be exposed as client-callable RPCs.
REVOKE EXECUTE ON FUNCTION public.guard_vehicle_dispatch_changes() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.validate_hotel_reception_integrity() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.prevent_removing_reception_group_member() FROM PUBLIC, anon, authenticated;

-- Exact duplicate of transfers_reception_idx; retain the original index.
DROP INDEX IF EXISTS public.transfers_reception_id_idx;
