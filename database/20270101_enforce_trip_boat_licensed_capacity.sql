-- Prevent confirmed/non-cancelled bookings from exceeding a boat's licensed capacity.
-- Uses a transaction-scoped advisory lock so concurrent booking inserts cannot overfill a trip.
CREATE OR REPLACE FUNCTION public.enforce_trip_boat_capacity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  licensed_capacity integer;
  already_booked integer;
  incoming_pax integer;
BEGIN
  IF NEW.status = 'cancelled' THEN
    RETURN NEW;
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.trip_id::text, 20270101));

  SELECT b.licensed_capacity
    INTO licensed_capacity
  FROM public.trips t
  JOIN public.boats b ON b.id = t.boat_id
  WHERE t.id = NEW.trip_id
  FOR UPDATE OF t;

  IF licensed_capacity IS NULL OR licensed_capacity <= 0 THEN
    RAISE EXCEPTION 'لا توجد سعة مرخصة صحيحة للمركب المرتبط بالرحلة.';
  END IF;

  SELECT COALESCE(SUM(b.adults + b.children + b.infants), 0)::integer
    INTO already_booked
  FROM public.bookings b
  WHERE b.trip_id = NEW.trip_id
    AND b.status <> 'cancelled'
    AND b.id IS DISTINCT FROM NEW.id;

  incoming_pax := COALESCE(NEW.adults, 0) + COALESCE(NEW.children, 0) + COALESCE(NEW.infants, 0);

  IF already_booked + incoming_pax > licensed_capacity THEN
    RAISE EXCEPTION 'تجاوز سعة المركب المرخصة. السعة: %، المحجوز: %، الحجز الجديد: %.',
      licensed_capacity, already_booked, incoming_pax
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS bookings_enforce_trip_boat_capacity ON public.bookings;
CREATE TRIGGER bookings_enforce_trip_boat_capacity
BEFORE INSERT OR UPDATE OF trip_id, adults, children, infants, status
ON public.bookings
FOR EACH ROW
EXECUTE FUNCTION public.enforce_trip_boat_capacity();
