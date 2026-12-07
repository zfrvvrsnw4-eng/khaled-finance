BEGIN;

-- Return posted journal movement totals per account without transferring every
-- journal line to the browser. SECURITY INVOKER keeps tenant RLS in force.
CREATE OR REPLACE FUNCTION public.get_account_ledger_totals()
RETURNS TABLE (
  account_id uuid,
  total_debit numeric,
  total_credit numeric
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path TO public, pg_temp
AS $function$
  SELECT
    a.id,
    COALESCE(SUM(jl.debit) FILTER (WHERE je.id IS NOT NULL), 0),
    COALESCE(SUM(jl.credit) FILTER (WHERE je.id IS NOT NULL), 0)
  FROM public.accounts a
  LEFT JOIN public.journal_lines jl
    ON jl.account_id = a.id
   AND jl.organization_id = a.organization_id
  LEFT JOIN public.journal_entries je
    ON je.id = jl.journal_entry_id
   AND je.organization_id = jl.organization_id
   AND je.status = 'posted'
  WHERE a.organization_id = private.current_organization_id()
  GROUP BY a.id;
$function$;

REVOKE ALL ON FUNCTION public.get_account_ledger_totals() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_account_ledger_totals() FROM anon;
GRANT EXECUTE ON FUNCTION public.get_account_ledger_totals() TO authenticated;

COMMIT;