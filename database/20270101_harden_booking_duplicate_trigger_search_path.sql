-- Harden the duplicate-booking trigger against mutable search_path resolution.
-- Applied to the connected SHARM CRUISE Supabase project.
ALTER FUNCTION public.prevent_duplicate_sharm_bookings()
  SET search_path = public, pg_temp;
