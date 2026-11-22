-- Khaled Finance: read-only production readiness diagnostics
-- Run in Supabase SQL Editor or a trusted read-only SQL client.
-- This script does not insert, update, delete, or change schema/data.

WITH checks AS (
  SELECT
    'active_transactions_without_posted_entry'::text AS check_name,
    COUNT(*)::bigint AS issue_count,
    'Every active transaction should have a posted journal entry.'::text AS meaning
  FROM public.transactions t
  WHERE t.status = 'active'
    AND NOT EXISTS (
      SELECT 1 FROM public.journal_entries je
      WHERE je.transaction_id = t.id AND je.status = 'posted'
    )

  UNION ALL
  SELECT
    'posted_entries_without_lines',
    COUNT(*),
    'Every posted journal entry should contain journal lines.'
  FROM public.journal_entries je
  WHERE je.status = 'posted'
    AND NOT EXISTS (
      SELECT 1 FROM public.journal_lines jl
      WHERE jl.journal_entry_id = je.id
    )

  UNION ALL
  SELECT
    'unbalanced_posted_entries',
    COUNT(*),
    'Posted journal entries must have equal total debits and credits.'
  FROM (
    SELECT je.id
    FROM public.journal_entries je
    JOIN public.journal_lines jl ON jl.journal_entry_id = je.id
    WHERE je.status = 'posted'
    GROUP BY je.id
    HAVING ABS(COALESCE(SUM(jl.debit), 0) - COALESCE(SUM(jl.credit), 0)) > 0.005
  ) unbalanced

  UNION ALL
  SELECT
    'public_tables_without_rls',
    COUNT(*),
    'All exposed public tables should have row-level security enabled.'
  FROM pg_tables t
  JOIN pg_class c ON c.relname = t.tablename
  JOIN pg_namespace n ON n.oid = c.relnamespace
                    AND n.nspname = t.schemaname
  WHERE t.schemaname = 'public'
    AND NOT c.relrowsecurity

  UNION ALL
  SELECT
    'security_definer_without_fixed_search_path',
    COUNT(*),
    'SECURITY DEFINER functions should set a fixed search_path.'
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prosecdef
    AND NOT COALESCE(array_to_string(p.proconfig, ','), '') ILIKE '%search_path=%'

  UNION ALL
  SELECT
    'security_definer_executable_by_anon',
    COUNT(*),
    'No exposed SECURITY DEFINER function should be executable by anon.'
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prosecdef
    AND has_function_privilege('anon', p.oid, 'EXECUTE')

  UNION ALL
  SELECT
    'test_named_accounts',
    COUNT(*),
    'Review and isolate test-named accounts before relying on financial totals.'
  FROM public.accounts
  WHERE account_name ILIKE '%test%'
     OR account_name ILIKE '%تجريب%'

  UNION ALL
  SELECT
    'test_named_projects',
    COUNT(*),
    'Review and isolate test-named projects before relying on financial totals.'
  FROM public.projects
  WHERE project_name ILIKE '%test%'
     OR project_name ILIKE '%تجريب%'

  UNION ALL
  SELECT
    'draft_journal_entries',
    COUNT(*),
    'Review draft entries; they are not included in posted ledger balances.'
  FROM public.journal_entries
  WHERE status = 'draft'

  UNION ALL
  SELECT
    'active_non_test_cash_bank_accounts',
    COUNT(*),
    'Count of active, non-test cash/bank accounts available for operational setup.'
  FROM public.accounts
  WHERE is_active
    AND account_type IN ('cash', 'bank')
    AND account_name NOT ILIKE '%test%'
    AND account_name NOT ILIKE '%تجريب%'
)
SELECT check_name, issue_count, meaning
FROM checks
ORDER BY check_name;
