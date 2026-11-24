BEGIN;
-- Unit-sale inserts are allowed through tenant-scoped RLS, while direct UPDATE
-- on project_units is intentionally withheld from authenticated users.
-- The AFTER trigger therefore must run with its owner's privileges.
CREATE OR REPLACE FUNCTION public.sync_project_unit_sale_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
BEGIN
  IF TG_OP = 'INSERT' AND NEW.status = 'active' THEN
    UPDATE public.project_units
    SET status = 'sold', updated_at = now()
    WHERE id = NEW.unit_id;
  ELSIF TG_OP = 'UPDATE' AND OLD.status IS DISTINCT FROM NEW.status THEN
    IF NEW.status = 'active' THEN
      UPDATE public.project_units
      SET status = 'sold', updated_at = now()
      WHERE id = NEW.unit_id;
    ELSIF NEW.status = 'cancelled' THEN
      UPDATE public.project_units
      SET status = 'available', updated_at = now()
      WHERE id = NEW.unit_id AND status = 'sold';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_project_unit_sale_status()
FROM PUBLIC, anon, authenticated;
COMMIT;
