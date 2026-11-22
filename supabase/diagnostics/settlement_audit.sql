-- Khaled Finance: read-only settlement and payout integrity audit
-- Run in Supabase SQL Editor or a trusted read-only SQL client.
-- This script does not insert, update, delete, or change schema/data.

WITH findings AS (
  SELECT
    'approved_settlements_without_allocations'::text AS check_name,
    COUNT(*)::bigint AS issue_count,
    'Approved settlements must retain their allocation snapshot.'::text AS meaning
  FROM public.project_settlements s
  WHERE s.status = 'approved'
    AND NOT EXISTS (
      SELECT 1 FROM public.settlement_allocations a
      WHERE a.settlement_id = s.id
    )

  UNION ALL
  SELECT
    'investor_payments_missing_posted_entry',
    COUNT(*),
    'Completed investor payments must reference a posted journal entry.'
  FROM public.settlement_payments sp
  LEFT JOIN public.journal_entries je ON je.id = sp.journal_entry_id
  WHERE sp.status = 'completed'
    AND (je.id IS NULL OR je.status <> 'posted')

  UNION ALL
  SELECT
    'investor_payments_transaction_mismatch',
    COUNT(*),
    'Completed investor payments must reference an active profit transaction.'
  FROM public.settlement_payments sp
  LEFT JOIN public.transactions t ON t.id = sp.transaction_id
  WHERE sp.status = 'completed'
    AND (t.id IS NULL OR t.status <> 'active' OR t.transaction_type <> 'profit')

  UNION ALL
  SELECT
    'investor_payments_amount_mismatch',
    COUNT(*),
    'Payment amount must match its linked transaction and journal entry.'
  FROM public.settlement_payments sp
  LEFT JOIN public.transactions t ON t.id = sp.transaction_id
  LEFT JOIN public.journal_entries je ON je.id = sp.journal_entry_id
  WHERE sp.status = 'completed'
    AND (
      t.amount IS DISTINCT FROM sp.amount
      OR t.from_account_id IS DISTINCT FROM sp.account_id
      OR je.transaction_id IS DISTINCT FROM sp.transaction_id
    )

  UNION ALL
  SELECT
    'investor_payment_over_allocation',
    COUNT(*),
    'Completed investor payouts must not exceed the approved allocation.'
  FROM (
    SELECT sp.allocation_id
    FROM public.settlement_payments sp
    JOIN public.settlement_allocations sa ON sa.id = sp.allocation_id
    WHERE sp.status = 'completed'
      AND sp.payment_type = 'profit_payout'
    GROUP BY sp.allocation_id, sa.net_payable
    HAVING SUM(sp.amount) > sa.net_payable + 0.01
  ) overpaid

  UNION ALL
  SELECT
    'owner_payments_missing_posted_entry',
    COUNT(*),
    'Completed owner closure payments must reference a posted journal entry.'
  FROM public.project_closure_payments pp
  LEFT JOIN public.journal_entries je ON je.id = pp.journal_entry_id
  WHERE pp.status = 'completed'
    AND (je.id IS NULL OR je.status <> 'posted')

  UNION ALL
  SELECT
    'owner_payments_transaction_mismatch',
    COUNT(*),
    'Completed owner payments must reference an active profit transaction.'
  FROM public.project_closure_payments pp
  LEFT JOIN public.transactions t ON t.id = pp.transaction_id
  LEFT JOIN public.journal_entries je ON je.id = pp.journal_entry_id
  WHERE pp.status = 'completed'
    AND (
      t.id IS NULL OR t.status <> 'active' OR t.transaction_type <> 'profit'
      OR t.amount IS DISTINCT FROM pp.amount
      OR t.from_account_id IS DISTINCT FROM pp.account_id
      OR je.transaction_id IS DISTINCT FROM pp.transaction_id
    )

  UNION ALL
  SELECT
    'owner_payments_without_closed_project',
    COUNT(*),
    'Owner closure payouts must belong to a completed project.'
  FROM public.project_closure_payments pp
  JOIN public.project_closures pc ON pc.id = pp.closure_id
  JOIN public.projects p ON p.id = pc.project_id
  WHERE pp.status = 'completed'
    AND p.status <> 'completed'

  UNION ALL
  SELECT
    'owner_payment_over_closure_due',
    COUNT(*),
    'Completed owner payments must not exceed the closure entitlement.'
  FROM (
    SELECT pp.closure_id
    FROM public.project_closure_payments pp
    JOIN public.project_closures pc ON pc.id = pp.closure_id
    WHERE pp.status = 'completed'
    GROUP BY pp.closure_id, pc.owner_profit_due
    HAVING SUM(pp.amount) > pc.owner_profit_due + 0.01
  ) overpaid

  UNION ALL
  SELECT
    'reversed_investor_payments_missing_reversal_entry',
    COUNT(*),
    'Reversed investor payments must reference a posted reversal entry.'
  FROM public.settlement_payments sp
  LEFT JOIN public.journal_entries je ON je.id = sp.reversal_journal_entry_id
  WHERE sp.status = 'reversed'
    AND (je.id IS NULL OR je.status <> 'posted')

  UNION ALL
  SELECT
    'reversed_owner_payments_missing_reversal_entry',
    COUNT(*),
    'Reversed owner payments must reference a posted reversal entry.'
  FROM public.project_closure_payments pp
  LEFT JOIN public.journal_entries je ON je.id = pp.reversal_journal_entry_id
  WHERE pp.status = 'reversed'
    AND (je.id IS NULL OR je.status <> 'posted')

  UNION ALL
  SELECT
    'owner_closures_without_owner_payable_accrual',
    COUNT(*),
    'A positive owner closure entitlement must have a posted payable credit.'
  FROM public.project_closures pc
  WHERE pc.owner_profit_due > 0.01
    AND NOT EXISTS (
      SELECT 1
      FROM public.journal_entries je
      JOIN public.journal_lines jl ON jl.journal_entry_id = je.id
      JOIN public.accounts a ON a.id = jl.account_id
      WHERE je.status = 'posted'
        AND a.project_id = pc.project_id
        AND a.account_type = 'liability'
        AND a.account_category = 'owner_profit_payable'
        AND jl.credit > 0
    )
)
SELECT check_name, issue_count, meaning
FROM findings
ORDER BY check_name;
