-- MIZAN DOC — PRODUCTION CUTOVER PHASE 03: COMPOSITE TENANT FOREIGN KEYS
-- DRAFT ONLY. NOT EXECUTED.
-- Run after phase 02 on a restored Production clone.
-- Existing single-column foreign keys are retained; tenant-aware composite
-- foreign keys are added alongside them as a defense-in-depth boundary.
-- Original ON DELETE RESTRICT behavior is preserved where present.

begin;
set local lock_timeout = '10s';
set local statement_timeout = '5min';

do $composite_tenant_fks$
declare
  v_fk record;
  v_new_name text;
  v_delete_clause text;
  v_sql text;
begin
  if (select count(*) from information_schema.columns
      where table_schema='public' and column_name='organization_id'
        and table_name = any(array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales'])) <> 27 then
    raise exception 'Expected organization_id on all 27 legacy Production tables after phase 02';
  end if;

  for v_fk in
    select
      c.oid,
      c.conname,
      src.relname as source_table,
      src_ns.nspname as source_schema,
      src_col.attname as source_column,
      dst.relname as target_table,
      dst_ns.nspname as target_schema,
      dst_col.attname as target_column,
      c.confdeltype
    from pg_constraint c
    join pg_class src on src.oid=c.conrelid
    join pg_namespace src_ns on src_ns.oid=src.relnamespace
    join pg_class dst on dst.oid=c.confrelid
    join pg_namespace dst_ns on dst_ns.oid=dst.relnamespace
    join pg_attribute src_col on src_col.attrelid=src.oid and src_col.attnum=c.conkey[1]
    join pg_attribute dst_col on dst_col.attrelid=dst.oid and dst_col.attnum=c.confkey[1]
    where c.contype='f'
      and src_ns.nspname='public'
      and dst_ns.nspname='public'
      and array_length(c.conkey,1)=1
      and array_length(c.confkey,1)=1
      and exists (select 1 from information_schema.columns
                  where table_schema='public' and table_name=src.relname and column_name='organization_id')
      and exists (select 1 from information_schema.columns
                  where table_schema='public' and table_name=dst.relname and column_name='organization_id')
    order by src.relname,c.conname
  loop
    v_new_name := left(v_fk.conname,44)||'_org_scope_fk';
    v_delete_clause := case when v_fk.confdeltype='r' then ' on delete restrict' else '' end;

    if not exists (
      select 1 from pg_constraint
      where conrelid=to_regclass(format('%I.%I',v_fk.source_schema,v_fk.source_table))
        and conname=v_new_name
    ) then
      v_sql := format(
        'alter table %I.%I add constraint %I foreign key (organization_id,%I) references %I.%I (organization_id,%I)%s not valid',
        v_fk.source_schema,v_fk.source_table,v_new_name,
        v_fk.source_column,v_fk.target_schema,v_fk.target_table,
        v_fk.target_column,v_delete_clause
      );
      execute v_sql;
    end if;

    execute format('alter table %I.%I validate constraint %I',
                   v_fk.source_schema,v_fk.source_table,v_new_name);
  end loop;
end;
$composite_tenant_fks$;

commit;
