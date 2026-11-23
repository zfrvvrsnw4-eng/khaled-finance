begin;
do $$
declare
  v_tables integer;
  v_constraints integer;
  v_rls integer;
  v_policies integer;
  v_client_grants integer;
  v_views integer;
  v_invoker_views integer;
  v_functions integer;
  v_triggers integer;
  v_rows bigint;
begin
  select count(*) into v_tables
  from information_schema.tables
  where table_schema='public' and table_type='BASE TABLE'
    and table_name = any(array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','user_profiles']);
  select count(*) into v_constraints
  from pg_constraint con
  join pg_class c on c.oid=con.conrelid
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relname=any(array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','user_profiles']);
  select count(*) into v_rls
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r' and c.relname=any(array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','user_profiles']) and c.relrowsecurity;
  select count(*) into v_policies from pg_policies
  where schemaname='public' and tablename=any(array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','user_profiles']);
  select count(*) into v_client_grants from information_schema.role_table_grants
  where table_schema='public' and table_name=any(array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','user_profiles']) and grantee in ('anon','authenticated');
  select count(*) into v_views from information_schema.views where table_schema='public';
  select count(*) into v_invoker_views from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='v' and c.reloptions @> array['security_invoker=true'];
  select count(*) into v_functions from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prokind='f';
  select count(*) into v_triggers from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where not t.tgisinternal and n.nspname='public';
  select (select count(*) from public.accounts) + (select count(*) from public.agreements) + (select count(*) from public.audit_logs) + (select count(*) from public.journal_entries) + (select count(*) from public.journal_lines) + (select count(*) from public.party_loss_ledger) + (select count(*) from public.party_loss_recovery_links) + (select count(*) from public.people) + (select count(*) from public.project_closure_payments) + (select count(*) from public.project_closures) + (select count(*) from public.project_cost_entries) + (select count(*) from public.project_settlements) + (select count(*) from public.project_units) + (select count(*) from public.projects) + (select count(*) from public.settlement_agreement_snapshots) + (select count(*) from public.settlement_allocations) + (select count(*) from public.settlement_payments) + (select count(*) from public.transaction_audit_log) + (select count(*) from public.transactions) + (select count(*) from public.unit_installment_allocations) + (select count(*) from public.unit_installments) + (select count(*) from public.unit_reservation_deposit_applications) + (select count(*) from public.unit_reservation_deposit_refunds) + (select count(*) from public.unit_reservation_deposits) + (select count(*) from public.unit_reservations) + (select count(*) from public.unit_sale_receipts) + (select count(*) from public.unit_sales) + (select count(*) from public.user_profiles) into v_rows;

  if v_tables<>28 or v_constraints<>188 or v_rls<>28 or v_policies<>0 or v_client_grants<>0
     or v_views<>5 or v_invoker_views<>5 or v_functions<>50 or v_triggers<>20 or v_rows<>0 then
    raise exception 'Legacy dev schema verification failed: tables %, constraints %, rls %, policies %, client grants %, views %, invoker views %, functions %, triggers %, rows %',
      v_tables,v_constraints,v_rls,v_policies,v_client_grants,v_views,v_invoker_views,v_functions,v_triggers,v_rows;
  end if;
end $$;
commit;