-- Dev-only acceptance step: make legacy tenant scope mandatory and expose read-only tenant-scoped access.
-- No legacy rows exist in the isolated development project; financial writes remain RPC-only and are still disabled.
begin;
do $$ begin
  if to_regclass('public.organizations') is null or to_regclass('public.projects') is null then
    raise exception 'Commercial and legacy schema must exist before enabling tenant RLS';
  end if;
  if exists(select 1 from public.projects) or exists(select 1 from public.transactions) then
    raise exception 'Refusing to set NOT NULL before a controlled tenant backfill/reconciliation';
  end if;
end $$;
alter table public.accounts alter column organization_id set not null;
create policy tenant_read_members on public.accounts for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.agreements alter column organization_id set not null;
create policy tenant_read_members on public.agreements for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.audit_logs alter column organization_id set not null;
create policy tenant_read_members on public.audit_logs for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant']));

alter table public.journal_entries alter column organization_id set not null;
create policy tenant_read_members on public.journal_entries for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.journal_lines alter column organization_id set not null;
create policy tenant_read_members on public.journal_lines for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.party_loss_ledger alter column organization_id set not null;
create policy tenant_read_members on public.party_loss_ledger for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.party_loss_recovery_links alter column organization_id set not null;
create policy tenant_read_members on public.party_loss_recovery_links for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.people alter column organization_id set not null;
create policy tenant_read_members on public.people for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.project_closure_payments alter column organization_id set not null;
create policy tenant_read_members on public.project_closure_payments for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.project_closures alter column organization_id set not null;
create policy tenant_read_members on public.project_closures for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.project_cost_entries alter column organization_id set not null;
create policy tenant_read_members on public.project_cost_entries for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.project_settlements alter column organization_id set not null;
create policy tenant_read_members on public.project_settlements for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.project_units alter column organization_id set not null;
create policy tenant_read_members on public.project_units for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.projects alter column organization_id set not null;
create policy tenant_read_members on public.projects for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.settlement_agreement_snapshots alter column organization_id set not null;
create policy tenant_read_members on public.settlement_agreement_snapshots for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.settlement_allocations alter column organization_id set not null;
create policy tenant_read_members on public.settlement_allocations for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.settlement_payments alter column organization_id set not null;
create policy tenant_read_members on public.settlement_payments for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.transaction_audit_log alter column organization_id set not null;
create policy tenant_read_members on public.transaction_audit_log for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant']));

alter table public.transactions alter column organization_id set not null;
create policy tenant_read_members on public.transactions for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.unit_installment_allocations alter column organization_id set not null;
create policy tenant_read_members on public.unit_installment_allocations for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.unit_installments alter column organization_id set not null;
create policy tenant_read_members on public.unit_installments for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.unit_reservation_deposit_applications alter column organization_id set not null;
create policy tenant_read_members on public.unit_reservation_deposit_applications for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.unit_reservation_deposit_refunds alter column organization_id set not null;
create policy tenant_read_members on public.unit_reservation_deposit_refunds for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.unit_reservation_deposits alter column organization_id set not null;
create policy tenant_read_members on public.unit_reservation_deposits for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.unit_reservations alter column organization_id set not null;
create policy tenant_read_members on public.unit_reservations for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.unit_sale_receipts alter column organization_id set not null;
create policy tenant_read_members on public.unit_sale_receipts for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));

alter table public.unit_sales alter column organization_id set not null;
create policy tenant_read_members on public.unit_sales for select to authenticated using (private.has_org_role(organization_id, array['organization_owner','accountant','operator','viewer']));
revoke all on public.accounts, public.agreements, public.audit_logs, public.journal_entries, public.journal_lines, public.party_loss_ledger, public.party_loss_recovery_links, public.people, public.project_closure_payments, public.project_closures, public.project_cost_entries, public.project_settlements, public.project_units, public.projects, public.settlement_agreement_snapshots, public.settlement_allocations, public.settlement_payments, public.transaction_audit_log, public.transactions, public.unit_installment_allocations, public.unit_installments, public.unit_reservation_deposit_applications, public.unit_reservation_deposit_refunds, public.unit_reservation_deposits, public.unit_reservations, public.unit_sale_receipts, public.unit_sales from anon, authenticated;
grant select on public.accounts, public.agreements, public.audit_logs, public.journal_entries, public.journal_lines, public.party_loss_ledger, public.party_loss_recovery_links, public.people, public.project_closure_payments, public.project_closures, public.project_cost_entries, public.project_settlements, public.project_units, public.projects, public.settlement_agreement_snapshots, public.settlement_allocations, public.settlement_payments, public.transaction_audit_log, public.transactions, public.unit_installment_allocations, public.unit_installments, public.unit_reservation_deposit_applications, public.unit_reservation_deposit_refunds, public.unit_reservation_deposits, public.unit_reservations, public.unit_sale_receipts, public.unit_sales to authenticated;
revoke all on table public.project_real_estate_financial_summary, public.project_unit_sales_summary, public.unit_installment_balances, public.unit_customer_statement_events, public.unit_customer_statement from anon, authenticated;
grant select on table public.project_real_estate_financial_summary, public.project_unit_sales_summary, public.unit_installment_balances, public.unit_customer_statement_events, public.unit_customer_statement to authenticated;
commit;