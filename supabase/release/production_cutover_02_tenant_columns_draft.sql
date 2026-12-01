-- MIZAN DOC — PRODUCTION CUTOVER PHASE 02: TENANT COLUMN BASELINE
-- DRAFT ONLY. NOT EXECUTED.
-- Preconditions: Phase 01 completed on an isolated restored Production clone.
-- The approved reset must have emptied all 27 legacy financial/business tables.
-- This phase fails closed if any table is missing, any row remains, or a tenant
-- column already exists (partial/manual migrations require reconciliation).

begin;
set local lock_timeout = '10s';
set local statement_timeout = '5min';

do $tenant_baseline$
declare
  v_table text;
  v_tables text[] := array[
    'accounts',
    'agreements',
    'audit_logs',
    'journal_entries',
    'journal_lines',
    'party_loss_ledger',
    'party_loss_recovery_links',
    'people',
    'project_closure_payments',
    'project_closures',
    'project_cost_entries',
    'project_settlements',
    'project_units',
    'projects',
    'settlement_agreement_snapshots',
    'settlement_allocations',
    'settlement_payments',
    'transaction_audit_log',
    'transactions',
    'unit_installment_allocations',
    'unit_installments',
    'unit_reservation_deposit_applications',
    'unit_reservation_deposit_refunds',
    'unit_reservation_deposits',
    'unit_reservations',
    'unit_sale_receipts',
    'unit_sales'
  ];
  v_org_id uuid;
  v_has_rows boolean;
begin
  select id into strict v_org_id
  from public.organizations
  where legal_name='Mizan Doc' and display_name='Mizan Doc' and status='active';

  if (select count(*) from public.organizations) <> 1 then
    raise exception 'Expected exactly one organization in this first-customer cutover';
  end if;

  foreach v_table in array v_tables loop
    if to_regclass('public.'||v_table) is null then
      raise exception 'Expected Production table public.% is missing',v_table;
    end if;

    if exists (select 1 from information_schema.columns
               where table_schema='public' and table_name=v_table and column_name='organization_id') then
      raise exception 'public.% already has organization_id; reconcile before continuing',v_table;
    end if;

    execute format('select exists(select 1 from public.%I)',v_table) into v_has_rows;
    if v_has_rows then
      raise exception 'public.% still contains rows; run and verify the approved test-data reset first',v_table;
    end if;

    execute format('alter table public.%I add column organization_id uuid not null',v_table);
    execute format('alter table public.%I add constraint %I unique (organization_id,id)',
                   v_table,left(v_table||'_org_id_id_uq',63));
    execute format('alter table public.%I add constraint %I foreign key (organization_id) references public.organizations(id) on delete restrict',
                   v_table,left(v_table||'_organization_id_fkey',63));
    execute format('create index %I on public.%I (organization_id)',
                   left(v_table||'_organization_id_idx',63),v_table);
  end loop;
end;
$tenant_baseline$;

commit;
