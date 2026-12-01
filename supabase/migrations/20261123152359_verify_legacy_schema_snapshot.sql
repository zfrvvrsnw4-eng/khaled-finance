do $$ declare v_tables integer; v_functions integer; v_triggers integer; v_views integer; begin
 select count(*) into v_tables from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and c.relname in ('accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','user_profiles');
 select count(*) into v_functions from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prokind='f';
 select count(*) into v_triggers from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and not t.tgisinternal;
 select count(*) into v_views from information_schema.views where table_schema='public';
 if v_tables<>28 or v_functions<46 or v_triggers<>20 or v_views<>5 then
   raise exception 'Legacy schema snapshot mismatch: tables %, functions %, triggers %, views %',v_tables,v_functions,v_triggers,v_views;
 end if;
end $$;