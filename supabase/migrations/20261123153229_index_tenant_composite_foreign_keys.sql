-- Add leading-column indexes for the organization-aware composite foreign keys.
-- These indexes support FK checks and tenant-scoped joins on the legacy accounting tables.
-- Safe to re-run; does not change business data or grants.
do $$
declare
  fk record;
  v_cols text;
  v_name text;
begin
  for fk in
    select con.conname, con.conrelid, con.conkey, c.relname table_name
    from pg_constraint con
    join pg_class c on c.oid=con.conrelid
    join pg_namespace n on n.oid=c.relnamespace
    where con.contype='f'
      and n.nspname='public'
      and c.relname in (
        'accounts','agreements','audit_logs','journal_entries','journal_lines',
        'party_loss_ledger','party_loss_recovery_links','people','project_closure_payments',
        'project_closures','project_cost_entries','project_settlements','project_units','projects',
        'settlement_agreement_snapshots','settlement_allocations','settlement_payments',
        'transaction_audit_log','transactions','unit_installment_allocations','unit_installments',
        'unit_reservation_deposit_applications','unit_reservation_deposit_refunds',
        'unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales'
      )
  loop
    if not exists (
      select 1 from pg_index i
      where i.indrelid=fk.conrelid
        and i.indisvalid and i.indisready and i.indpred is null
        and (
          select array_agg(k.attnum::smallint order by k.ord)
          from unnest(i.indkey) with ordinality as k(attnum,ord)
          where k.ord <= cardinality(fk.conkey)
        ) = fk.conkey
    ) then
      select string_agg(quote_ident(a.attname), ', ' order by k.ord)
      into v_cols
      from unnest(fk.conkey) with ordinality as k(attnum,ord)
      join pg_attribute a on a.attrelid=fk.conrelid and a.attnum=k.attnum;
      v_name := 'ix_' || left(fk.table_name, 28) || '_' || substr(md5(fk.conname),1,10);
      execute format('create index if not exists %I on public.%I (%s)',v_name,fk.table_name,v_cols);
    end if;
  end loop;
end $$;
