BEGIN;

-- Aggregate all visible projects in one request instead of one RPC per project.
-- SECURITY INVOKER preserves the caller's privileges and tenant RLS policies.
CREATE OR REPLACE FUNCTION public.get_projects_financial_results(
  p_period_start date,
  p_period_end date
)
RETURNS TABLE (
  project_id uuid,
  total_revenue numeric,
  total_expenses numeric,
  net_result numeric
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path TO public, pg_temp
AS $function$
BEGIN
  IF p_period_start IS NULL OR p_period_end IS NULL THEN
    RAISE EXCEPTION 'Period is required';
  END IF;

  IF p_period_end < p_period_start THEN
    RAISE EXCEPTION 'Invalid financial period';
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    COALESCE(SUM(
      CASE WHEN a.account_type = 'revenue' AND je.id IS NOT NULL
        THEN jl.credit - jl.debit ELSE 0 END
    ), 0),
    COALESCE(SUM(
      CASE WHEN a.account_type = 'expense' AND je.id IS NOT NULL
        THEN jl.debit - jl.credit ELSE 0 END
    ), 0),
    COALESCE(SUM(
      CASE
        WHEN a.account_type = 'revenue' AND je.id IS NOT NULL
          THEN jl.credit - jl.debit
        WHEN a.account_type = 'expense' AND je.id IS NOT NULL
          THEN jl.credit - jl.debit
        ELSE 0
      END
    ), 0)
  FROM public.projects p
  LEFT JOIN public.accounts a
    ON a.project_id = p.id
   AND a.organization_id = p.organization_id
   AND a.account_type IN ('revenue', 'expense')
  LEFT JOIN public.journal_lines jl
    ON jl.account_id = a.id
   AND jl.organization_id = a.organization_id
  LEFT JOIN public.journal_entries je
    ON je.id = jl.journal_entry_id
   AND je.organization_id = jl.organization_id
   AND je.status = 'posted'
   AND je.entry_date >= p_period_start
   AND je.entry_date < (p_period_end + 1)
  WHERE p.organization_id = private.current_organization_id()
  GROUP BY p.id;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_projects_financial_results(date, date) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_projects_financial_results(date, date) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_projects_financial_results(date, date) TO authenticated;

COMMIT;
