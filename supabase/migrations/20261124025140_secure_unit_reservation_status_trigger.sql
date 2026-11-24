BEGIN;
-- Reservation status changes must synchronize the unit status even though
-- authenticated users cannot directly UPDATE project_units.
CREATE OR REPLACE FUNCTION public.sync_unit_reservation_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_unit_id uuid;
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.unit_id IS DISTINCT FROM NEW.unit_id THEN
    RAISE EXCEPTION 'لا يمكن نقل الحجز إلى وحدة أخرى؛ ألغِ الحجز وأنشئ حجزًا جديدًا';
  END IF;

  v_unit_id := NEW.unit_id;

  IF EXISTS (
    SELECT 1 FROM public.unit_sales s
    WHERE s.unit_id = v_unit_id AND s.status = 'active'
  ) THEN
    UPDATE public.project_units
    SET status = 'sold', updated_at = now()
    WHERE id = v_unit_id;
  ELSIF EXISTS (
    SELECT 1 FROM public.unit_reservations r
    WHERE r.unit_id = v_unit_id AND r.status = 'active'
  ) THEN
    UPDATE public.project_units
    SET status = 'reserved', updated_at = now()
    WHERE id = v_unit_id;
  ELSE
    UPDATE public.project_units
    SET status = 'available', updated_at = now()
    WHERE id = v_unit_id AND status <> 'delivered';
  END IF;

  RETURN NULL;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_unit_reservation_status()
FROM PUBLIC, anon, authenticated;
COMMIT;
