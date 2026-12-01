-- MIZAN DOC — PRODUCTION CUTOVER PHASE 10: TENANT ASSIGNMENT TRIGGERS
-- DRAFT ONLY. NOT EXECUTED.
-- Exact trigger function body copied from live Development catalog after read-only review.
-- Apply only after phases 01-06 on a restored Production clone.
-- Does not modify existing rows; triggers apply to future INSERT/UPDATE only.

begin;
set local lock_timeout='10s';
set local statement_timeout='5min';

CREATE OR REPLACE FUNCTION private.financial_record_organization_id(p_table text, p_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare v_org_id uuid;
begin
  if p_id is null then return null; end if;
  if p_table not in (
    'accounts','agreements','audit_logs','journal_entries','journal_lines',
    'party_loss_ledger','party_loss_recovery_links','people',
    'project_closure_payments','project_closures','project_cost_entries',
    'project_settlements','project_units','projects',
    'settlement_agreement_snapshots','settlement_allocations','settlement_payments',
    'transaction_audit_log','transactions','unit_installment_allocations',
    'unit_installments','unit_reservation_deposit_applications',
    'unit_reservation_deposit_refunds','unit_reservation_deposits',
    'unit_reservations','unit_sale_receipts','unit_sales'
  ) then
    raise exception 'Unsupported financial parent table';
  end if;
  execute format('select organization_id from public.%I where id = $1',p_table)
    into v_org_id using p_id;
  return v_org_id;
end;
$function$


revoke all on function private.financial_record_organization_id(text,uuid) from public, anon;
grant execute on function private.financial_record_organization_id(text,uuid) to authenticated;

do $guard$
declare
  v_missing text;
begin
  if to_regprocedure('private.financial_record_organization_id(text,uuid)') is null
     or to_regprocedure('private.current_organization_id()') is null
     or to_regprocedure('private.has_financial_role(uuid,text[])') is null then
    raise exception 'Phase 10 aborted: tenant authorization helpers missing';
  end if;

  select string_agg(t, ', ' order by t) into v_missing
  from unnest(array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','project_owner_capital_closure_payments']::text[]) t
  where to_regclass(format('public.%I',t)) is null;
  if v_missing is not null then
    raise exception 'Phase 10 aborted: required tenant tables missing: %',v_missing;
  end if;

  select string_agg(t, ', ' order by t) into v_missing
  from unnest(array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','project_owner_capital_closure_payments']::text[]) t
  where not exists (
    select 1 from information_schema.columns c
    where c.table_schema='public' and c.table_name=t and c.column_name='organization_id'
  );
  if v_missing is not null then
    raise exception 'Phase 10 aborted: organization_id missing on: %',v_missing;
  end if;

  if exists (
    select 1 from pg_trigger tr
    join pg_class c on c.oid=tr.tgrelid
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and not tr.tgisinternal
      and tr.tgname='trg_assign_organization_id'
      and c.relname=any(array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','project_owner_capital_closure_payments']::text[])
  ) then
    raise exception 'Phase 10 aborted: one or more tenant assignment triggers already exist; reconcile before retry';
  end if;
end;
$guard$;

CREATE OR REPLACE FUNCTION private.assign_financial_organization_id()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  v_org_id uuid := new.organization_id;
  v_refs jsonb := '[]'::jsonb;
  v_ref jsonb;
  v_parent_id uuid;
  v_parent_table text;
  v_parent_org uuid;
begin
  case tg_table_name
    when 'accounts' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','projects','id',new.project_id),
        jsonb_build_object('table','people','id',new.owner_person_id));
    when 'agreements' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','projects','id',new.project_id),
        jsonb_build_object('table','people','id',new.person_id));
    when 'transactions' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','projects','id',new.project_id),
        jsonb_build_object('table','people','id',new.person_id),
        jsonb_build_object('table','accounts','id',new.from_account_id),
        jsonb_build_object('table','accounts','id',new.to_account_id));
    when 'journal_entries' then
      v_refs := jsonb_build_array(jsonb_build_object('table','transactions','id',new.transaction_id));
    when 'journal_lines' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','journal_entries','id',new.journal_entry_id),
        jsonb_build_object('table','accounts','id',new.account_id));
    when 'transaction_audit_log' then
      v_refs := jsonb_build_array(jsonb_build_object('table','transactions','id',new.transaction_id));
    when 'project_settlements' then
      v_refs := jsonb_build_array(jsonb_build_object('table','projects','id',new.project_id));
    when 'settlement_allocations' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','project_settlements','id',new.settlement_id),
        jsonb_build_object('table','people','id',new.person_id));
    when 'settlement_agreement_snapshots' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','project_settlements','id',new.settlement_id),
        jsonb_build_object('table','agreements','id',new.original_agreement_id),
        jsonb_build_object('table','people','id',new.person_id));
    when 'settlement_payments' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','settlement_allocations','id',new.allocation_id),
        jsonb_build_object('table','accounts','id',new.account_id),
        jsonb_build_object('table','transactions','id',new.transaction_id),
        jsonb_build_object('table','journal_entries','id',new.journal_entry_id),
        jsonb_build_object('table','journal_entries','id',new.reversal_journal_entry_id));
    when 'party_loss_ledger' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','projects','id',new.project_id),
        jsonb_build_object('table','people','id',new.person_id),
        jsonb_build_object('table','project_settlements','id',new.settlement_id));
    when 'party_loss_recovery_links' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','party_loss_ledger','id',new.original_loss_entry_id),
        jsonb_build_object('table','party_loss_ledger','id',new.recovery_entry_id));
    when 'project_closures' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','projects','id',new.project_id),
        jsonb_build_object('table','project_settlements','id',new.final_settlement_id));
    when 'project_closure_payments' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','project_closures','id',new.closure_id),
        jsonb_build_object('table','accounts','id',new.account_id),
        jsonb_build_object('table','transactions','id',new.transaction_id),
        jsonb_build_object('table','journal_entries','id',new.journal_entry_id),
        jsonb_build_object('table','journal_entries','id',new.reversal_journal_entry_id));
    when 'project_cost_entries' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','projects','id',new.project_id),
        jsonb_build_object('table','accounts','id',new.account_id),
        jsonb_build_object('table','transactions','id',new.transaction_id));
    when 'project_units' then
      v_refs := jsonb_build_array(jsonb_build_object('table','projects','id',new.project_id));
    when 'unit_sales' then
      v_refs := jsonb_build_array(jsonb_build_object('table','project_units','id',new.unit_id));
    when 'unit_installments' then
      v_refs := jsonb_build_array(jsonb_build_object('table','unit_sales','id',new.sale_id));
    when 'unit_installment_allocations' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','unit_installments','id',new.installment_id),
        jsonb_build_object('table','unit_sale_receipts','id',new.receipt_id));
    when 'unit_sale_receipts' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','unit_sales','id',new.sale_id),
        jsonb_build_object('table','accounts','id',new.account_id),
        jsonb_build_object('table','transactions','id',new.transaction_id));
    when 'unit_reservations' then
      v_refs := jsonb_build_array(jsonb_build_object('table','project_units','id',new.unit_id));
    when 'unit_reservation_deposits' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','unit_reservations','id',new.reservation_id),
        jsonb_build_object('table','accounts','id',new.account_id),
        jsonb_build_object('table','accounts','id',new.liability_account_id),
        jsonb_build_object('table','transactions','id',new.transaction_id));
    when 'unit_reservation_deposit_refunds' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','unit_reservation_deposits','id',new.deposit_id),
        jsonb_build_object('table','accounts','id',new.account_id),
        jsonb_build_object('table','transactions','id',new.transaction_id));
    when 'unit_reservation_deposit_applications' then
      v_refs := jsonb_build_array(
        jsonb_build_object('table','unit_reservation_deposits','id',new.deposit_id),
        jsonb_build_object('table','unit_sales','id',new.sale_id),
        jsonb_build_object('table','unit_sale_receipts','id',new.receipt_id),
        jsonb_build_object('table','transactions','id',new.transaction_id));
    else
      v_refs := '[]'::jsonb;
  end case;

  for v_ref in select value from jsonb_array_elements(v_refs)
  loop
    v_parent_table := v_ref->>'table';
    v_parent_id := nullif(v_ref->>'id','')::uuid;
    if v_parent_id is null then continue; end if;
    v_parent_org := private.financial_record_organization_id(v_parent_table,v_parent_id);
    if v_parent_org is null then
      raise exception 'Parent record % in % has no organization scope',v_parent_id,v_parent_table
        using errcode='23503';
    end if;
    if v_org_id is null then
      v_org_id := v_parent_org;
    elsif v_org_id <> v_parent_org then
      raise exception 'Cross-organization financial reference rejected'
        using errcode='23514';
    end if;
  end loop;

  if v_org_id is null then
    v_org_id := private.current_organization_id();
  end if;
  if v_org_id is null then
    raise exception 'An active organization context is required' using errcode='42501';
  end if;
  if not private.has_financial_role(v_org_id,array['organization_owner','accountant','operator']) then
    raise exception 'Active organization write permission required' using errcode='42501';
  end if;

  new.organization_id := v_org_id;
  return new;
end;
$function$


revoke all on function private.assign_financial_organization_id() from public, anon;
grant execute on function private.assign_financial_organization_id() to authenticated;

do $triggers$
declare v_table text;
begin
  foreach v_table in array array['accounts','agreements','audit_logs','journal_entries','journal_lines','party_loss_ledger','party_loss_recovery_links','people','project_closure_payments','project_closures','project_cost_entries','project_settlements','project_units','projects','settlement_agreement_snapshots','settlement_allocations','settlement_payments','transaction_audit_log','transactions','unit_installment_allocations','unit_installments','unit_reservation_deposit_applications','unit_reservation_deposit_refunds','unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales','project_owner_capital_closure_payments']::text[]
  loop
    execute format(
      'create trigger trg_assign_organization_id before insert or update on public.%I for each row execute function private.assign_financial_organization_id()',
      v_table
    );
  end loop;
end;
$triggers$;

commit;
