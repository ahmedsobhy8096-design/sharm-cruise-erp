-- Only signed-in staff may invoke the approval RPC.
-- The function also enforces manager role internally.
REVOKE EXECUTE ON FUNCTION public.approve_external_boat_handoff(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_external_boat_handoff(uuid) TO authenticated;
