-- Restrict direct DML to operations that are safe for the current UI.
-- Ledger details and unit installments are created only by tenant-guarded private RPCs.
-- Master-data edits use column-level grants; deletions are soft-state changes only.
begin;

revoke delete on table public.accounts, public.agreements, public.people, public.projects from authenticated;
drop policy if exists accounts_tenant_delete on public.accounts;
drop policy if exists agreements_tenant_delete on public.agreements;
drop policy if exists people_tenant_delete on public.people;
drop policy if exists projects_tenant_delete on public.projects;

revoke insert on table public.project_cost_entries, public.unit_sale_receipts, public.unit_installments from authenticated;
drop policy if exists project_cost_entries_tenant_insert on public.project_cost_entries;
drop policy if exists unit_sale_receipts_tenant_insert on public.unit_sale_receipts;
drop policy if exists unit_installments_tenant_insert on public.unit_installments;

revoke update on table public.project_units from authenticated;
drop policy if exists project_units_tenant_update on public.project_units;

revoke update on table public.accounts from authenticated;
grant update (account_name, account_category, is_active) on table public.accounts to authenticated;

revoke update on table public.projects from authenticated;
grant update (status) on table public.projects to authenticated;

revoke update on table public.people from authenticated;
grant update (full_name, phone, notes, is_active) on table public.people to authenticated;

revoke update on table public.agreements from authenticated;
grant update (
  project_id, person_id, capital_amount, investor_profit_allocation_pct,
  investor_loss_allocation_pct, baba_profit_cut_pct, agreement_date,
  valid_from, valid_to, is_terminated, notes
) on table public.agreements to authenticated;

revoke update on table public.unit_reservations from authenticated;
grant update (status, updated_at) on table public.unit_reservations to authenticated;

commit;
