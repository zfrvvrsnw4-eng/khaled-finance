CREATE OR REPLACE FUNCTION public.protect_account_identity_after_posting()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF (
        NEW.account_type IS DISTINCT FROM OLD.account_type
        OR NEW.project_id IS DISTINCT FROM OLD.project_id
        OR NEW.owner_person_id IS DISTINCT FROM OLD.owner_person_id
        OR NEW.currency IS DISTINCT FROM OLD.currency
    ) AND EXISTS (
        SELECT 1
        FROM public.journal_lines jl
        WHERE jl.account_id = OLD.id
    ) THEN
        RAISE EXCEPTION 'لا يمكن تغيير نوع الحساب أو ربطه بعد استخدامه في قيود يومية؛ أنشئ حسابًا جديدًا بدلًا من ذلك';
    END IF;

    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS protect_account_identity_after_posting_trigger ON public.accounts;
CREATE TRIGGER protect_account_identity_after_posting_trigger
BEFORE UPDATE OF account_type, project_id, owner_person_id, currency
ON public.accounts
FOR EACH ROW
EXECUTE FUNCTION public.protect_account_identity_after_posting();
