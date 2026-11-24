BEGIN;
-- Restore only the column-level UPDATE privileges required by the UI.
-- Existing tenant-scoped UPDATE RLS policies remain the authorization boundary.
GRANT UPDATE (account_name, account_category, is_active)
ON public.accounts TO authenticated;

GRANT UPDATE (
  project_id, person_id, capital_amount,
  investor_profit_allocation_pct, investor_loss_allocation_pct,
  baba_profit_cut_pct, agreement_date, valid_from, valid_to,
  notes, is_terminated
) ON public.agreements TO authenticated;

GRANT UPDATE (status)
ON public.projects TO authenticated;

GRANT UPDATE (is_active)
ON public.people TO authenticated;

GRANT UPDATE (status, updated_at)
ON public.unit_reservations TO authenticated;
COMMIT;
