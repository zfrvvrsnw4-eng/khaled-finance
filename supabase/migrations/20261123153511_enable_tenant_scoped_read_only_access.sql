-- Read-only tenant data-plane access for the legacy accounting schema.
-- Every row is visible only to active members of its owning organization.
-- No financial writes are enabled by this migration; those remain behind tenant-aware RPCs.
do $$
declare t text;
begin
  foreach t in array array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales'] loop
    if not exists (
      select 1 from information_schema.columns
      where table_schema='public' and table_name=t
        and column_name='organization_id' and is_nullable='NO'
    ) then
      raise exception 'Missing required non-null organization_id on %',t;
    end if;
    execute format('drop policy if exists tenant_member_read on public.%I',t);
    execute format(
      'create policy tenant_member_read on public.%I for select to authenticated using ((select private.has_active_org_membership(organization_id)))',
      t
    );
  end loop;
end $$;

grant select on public.accounts, public.agreements, public.audit_logs, public.journal_entries, public.journal_lines, public.party_loss_ledger, public.party_loss_recovery_links, public.people, public.project_closure_payments, public.project_closures, public.project_cost_entries, public.project_settlements, public.project_units, public.projects, public.settlement_agreement_snapshots, public.settlement_allocations, public.settlement_payments, public.transaction_audit_log, public.transactions, public.unit_installment_allocations, public.unit_installments, public.unit_reservation_deposit_applications, public.unit_reservation_deposit_refunds, public.unit_reservation_deposits, public.unit_reservations, public.unit_sale_receipts, public.unit_sales to authenticated;
grant select on public.project_real_estate_financial_summary, public.project_unit_sales_summary, public.unit_customer_statement, public.unit_customer_statement_events, public.unit_installment_balances to authenticated;

do $$
declare v text;
begin
  foreach v in array array['project_real_estate_financial_summary','project_unit_sales_summary','unit_customer_statement','unit_customer_statement_events','unit_installment_balances'] loop
    if not exists (
      select 1 from pg_class c
      join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='public' and c.relname=v and c.relkind='v'
        and c.reloptions @> array['security_invoker=true']
    ) then
      raise exception 'View % must use security_invoker=true',v;
    end if;
  end loop;
end $$;
