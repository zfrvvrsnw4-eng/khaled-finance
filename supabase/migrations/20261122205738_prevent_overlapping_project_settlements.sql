CREATE OR REPLACE FUNCTION public.prevent_overlapping_project_settlements()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.period_start IS NULL OR NEW.period_end IS NULL OR NEW.period_end < NEW.period_start THEN
        RAISE EXCEPTION 'فترة التسوية غير صحيحة';
    END IF;

    IF NEW.status <> 'reversed' THEN
        PERFORM pg_advisory_xact_lock(hashtextextended(NEW.project_id::text, 0));

        IF EXISTS (
            SELECT 1
            FROM public.project_settlements existing
            WHERE existing.project_id = NEW.project_id
              AND existing.id IS DISTINCT FROM NEW.id
              AND existing.status <> 'reversed'
              AND daterange(existing.period_start, existing.period_end, '[]')
                  && daterange(NEW.period_start, NEW.period_end, '[]')
        ) THEN
            RAISE EXCEPTION 'توجد تسوية أخرى تتداخل مع هذه الفترة للمشروع';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS prevent_overlapping_project_settlements_trigger ON public.project_settlements;
CREATE TRIGGER prevent_overlapping_project_settlements_trigger
BEFORE INSERT OR UPDATE OF project_id, period_start, period_end, status
ON public.project_settlements
FOR EACH ROW
EXECUTE FUNCTION public.prevent_overlapping_project_settlements();
