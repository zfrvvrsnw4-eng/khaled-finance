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

  UNION ALL
  SELECT
    'investor_payout_journal_lines_mismatch',
    COUNT(*),
    'Investor payout entry must debit the investor payable and credit the selected cash/bank account for the exact payment amount.'
  FROM public.settlement_payments sp
  JOIN public.transactions t ON t.id = sp.transaction_id
  WHERE sp.status = 'completed'
    AND (
      (SELECT COALESCE(SUM(jl.debit),0) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=sp.journal_entry_id AND jl.account_id=t.to_account_id) <> sp.amount
      OR
      (SELECT COALESCE(SUM(jl.credit),0) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=sp.journal_entry_id AND jl.account_id=t.from_account_id) <> sp.amount
      OR
      (SELECT COUNT(*) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=sp.journal_entry_id) <> 2
    )

  UNION ALL
  SELECT
    'owner_payout_journal_lines_mismatch',
    COUNT(*),
    'Owner payout entry must debit the owner payable and credit the selected cash/bank account for the exact payment amount.'
  FROM public.project_closure_payments pp
  JOIN public.transactions t ON t.id = pp.transaction_id
  WHERE pp.status = 'completed'
    AND (
      (SELECT COALESCE(SUM(jl.debit),0) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=pp.journal_entry_id AND jl.account_id=t.to_account_id) <> pp.amount
      OR
      (SELECT COALESCE(SUM(jl.credit),0) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=pp.journal_entry_id AND jl.account_id=t.from_account_id) <> pp.amount
      OR
      (SELECT COUNT(*) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=pp.journal_entry_id) <> 2
    )

  UNION ALL
  SELECT
    'investor_reversal_journal_lines_mismatch',
    COUNT(*),
    'Investor payout reversal must debit the original cash/bank account and credit the investor payable.'
  FROM public.settlement_payments sp
  JOIN public.transactions t ON t.id=sp.transaction_id
  WHERE sp.status='reversed'
    AND (
      (SELECT COALESCE(SUM(jl.debit),0) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=sp.reversal_journal_entry_id AND jl.account_id=t.from_account_id) <> sp.amount
      OR
      (SELECT COALESCE(SUM(jl.credit),0) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=sp.reversal_journal_entry_id AND jl.account_id=t.to_account_id) <> sp.amount
      OR
      (SELECT COUNT(*) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=sp.reversal_journal_entry_id) <> 2
    )

  UNION ALL
  SELECT
    'owner_reversal_journal_lines_mismatch',
    COUNT(*),
    'Owner payout reversal must debit the original cash/bank account and credit the owner payable.'
  FROM public.project_closure_payments pp
  JOIN public.transactions t ON t.id=pp.transaction_id
  WHERE pp.status='reversed'
    AND (
      (SELECT COALESCE(SUM(jl.debit),0) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=pp.reversal_journal_entry_id AND jl.account_id=t.from_account_id) <> pp.amount
      OR
      (SELECT COALESCE(SUM(jl.credit),0) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=pp.reversal_journal_entry_id AND jl.account_id=t.to_account_id) <> pp.amount
      OR
      (SELECT COUNT(*) FROM public.journal_lines jl
       WHERE jl.journal_entry_id=pp.reversal_journal_entry_id) <> 2
    )

  UNION ALL
  SELECT
    'investor_payable_balance_mismatch',
    COUNT(*),
    'Project investor-profit payable ledger balance must equal approved investor entitlements less completed payouts.'
  FROM (
    SELECT p.id AS project_id,
      COALESCE((
        SELECT SUM(a.net_payable)
        FROM public.project_settlements s
        JOIN public.settlement_allocations a ON a.settlement_id=s.id
        WHERE s.project_id=p.id AND s.status='approved' AND a.party_type='investor'
      ),0)
      -
      COALESCE((
        SELECT SUM(sp.amount)
        FROM public.settlement_payments sp
        JOIN public.settlement_allocations a ON a.id=sp.allocation_id
        JOIN public.project_settlements s ON s.id=a.settlement_id
        WHERE s.project_id=p.id AND sp.status='completed' AND sp.payment_type='profit_payout'
      ),0) AS expected_balance,
      COALESCE((
        SELECT SUM(ac.opening_balance + COALESCE((
          SELECT SUM(jl.credit-jl.debit)
          FROM public.journal_lines jl
          JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
          WHERE jl.account_id=ac.id
        ),0))
        FROM public.accounts ac
        WHERE ac.project_id=p.id AND ac.account_type='liability'
          AND ac.account_category='investor_profit_payable' AND ac.currency='EGP'
      ),0) AS actual_balance
    FROM public.projects p
  ) balances
  WHERE ABS(expected_balance-actual_balance)>0.01

  UNION ALL
  SELECT
    'owner_payable_balance_mismatch',
    COUNT(*),
    'Project owner-profit payable ledger balance must equal the closure entitlement less completed owner payouts.'
  FROM (
    SELECT p.id AS project_id,
      COALESCE((
        SELECT SUM(pc.owner_profit_due)
        FROM public.project_closures pc
        WHERE pc.project_id=p.id
      ),0)
      -
      COALESCE((
        SELECT SUM(pp.amount)
        FROM public.project_closure_payments pp
        JOIN public.project_closures pc ON pc.id=pp.closure_id
        WHERE pc.project_id=p.id AND pp.status='completed'
      ),0) AS expected_balance,
      COALESCE((
        SELECT SUM(ac.opening_balance + COALESCE((
          SELECT SUM(jl.credit-jl.debit)
          FROM public.journal_lines jl
          JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
          WHERE jl.account_id=ac.id
        ),0))
        FROM public.accounts ac
        WHERE ac.project_id=p.id AND ac.account_type='liability'
          AND ac.account_category='owner_profit_payable' AND ac.currency='EGP'
      ),0) AS actual_balance
    FROM public.projects p
  ) balances
  WHERE ABS(expected_balance-actual_balance)>0.01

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
