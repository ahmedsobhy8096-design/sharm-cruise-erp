-- Prevent identical active bookings from being inserted more than once.
-- Existing duplicate rows are preserved; this guard blocks new duplicates.
CREATE OR REPLACE FUNCTION public.prevent_duplicate_sharm_bookings()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  duplicate_key text;
BEGIN
  IF NEW.status = 'cancelled' THEN
    RETURN NEW;
  END IF;

  duplicate_key := concat_ws('|',
    NEW.trip_id::text,
    NEW.office_id::text,
    coalesce(NEW.hotel_id::text, ''),
    coalesce(regexp_replace(NEW.client_phone, '[^0-9]', '', 'g'), ''),
    coalesce(NEW.adults, 0)::text,
    coalesce(NEW.children, 0)::text,
    coalesce(NEW.infants, 0)::text,
    coalesce(NEW.unit_price, 0)::text,
    coalesce(NEW.currency, 'EGP')
  );

  PERFORM pg_advisory_xact_lock(hashtextextended(duplicate_key, 0));

  IF EXISTS (
    SELECT 1
    FROM public.bookings b
    WHERE b.id IS DISTINCT FROM NEW.id
      AND b.status <> 'cancelled'
      AND b.trip_id = NEW.trip_id
      AND b.office_id = NEW.office_id
      AND b.hotel_id IS NOT DISTINCT FROM NEW.hotel_id
      AND regexp_replace(coalesce(b.client_phone, ''), '[^0-9]', '', 'g')
          = regexp_replace(coalesce(NEW.client_phone, ''), '[^0-9]', '', 'g')
      AND b.adults = NEW.adults
      AND b.children = NEW.children
      AND b.infants = NEW.infants
      AND b.unit_price = NEW.unit_price
      AND b.currency = NEW.currency
  ) THEN
    RAISE EXCEPTION 'DUPLICATE_BOOKING: identical booking already exists'
      USING ERRCODE = '23505';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS bookings_prevent_duplicate_sharm ON public.bookings;
CREATE TRIGGER bookings_prevent_duplicate_sharm
BEFORE INSERT OR UPDATE OF trip_id, office_id, hotel_id, client_phone,
  adults, children, infants, unit_price, currency, status
ON public.bookings
FOR EACH ROW
EXECUTE FUNCTION public.prevent_duplicate_sharm_bookings();

CREATE INDEX IF NOT EXISTS bookings_duplicate_guard_idx
ON public.bookings (trip_id, office_id, hotel_id, adults, children, infants)
WHERE status <> 'cancelled';
