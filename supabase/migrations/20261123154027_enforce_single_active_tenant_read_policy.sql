-- One fail-closed RLS policy per table, bound to the selected active organization.
begin;
do $qa$
declare t text;
begin
 foreach t in array array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales'] loop
   execute format('drop policy if exists tenant_read_members on public.%I',t);
   execute format('drop policy if exists tenant_member_read on public.%I',t);
   execute format('drop policy if exists %I on public.%I',t||'_tenant_select',t);
   execute format('drop policy if exists tenant_context_read on public.%I',t);
   if t in ('audit_logs','transaction_audit_log') then
     execute format(
       'create policy tenant_context_read on public.%I for select to authenticated using (organization_id = (select private.current_organization_id()) and (select private.has_org_role(organization_id, array[''organization_owner'',''accountant''])))',
       t
     );
   else
     execute format(
       'create policy tenant_context_read on public.%I for select to authenticated using (organization_id = (select private.current_organization_id()) and (select private.has_active_org_membership(organization_id)))',
       t
     );
   end if;
 end loop;
end $qa$;
commit;