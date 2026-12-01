-- MIZAN DOC — PRODUCTION CUTOVER PHASE 07: READ-ONLY POSTFLIGHT
-- SAFE READ-ONLY DIAGNOSTIC. No DDL/DML, no data deletion, no grants.
-- Run against the restored rehearsal clone after phases 01-06 and legacy RLS/RPC
-- hardening have been applied. Review every result set; zero rows in a failure
-- report is expected unless the query labels otherwise.

-- 1) Expected tenant-scoped tables missing organization_id.
with expected(table_name) as (
 values
 ('accounts'),('agreements'),('audit_logs'),('journal_entries'),('journal_lines'),
 ('party_loss_ledger'),('party_loss_recovery_links'),('people'),('project_closure_payments'),
 ('project_closures'),('project_cost_entries'),('project_settlements'),('project_units'),
 ('projects'),('settlement_agreement_snapshots'),('settlement_allocations'),
 ('settlement_payments'),('transaction_audit_log'),('transactions'),
 ('unit_installment_allocations'),('unit_installments'),
 ('unit_reservation_deposit_applications'),('unit_reservation_deposit_refunds'),
 ('unit_reservation_deposits'),('unit_reservations'),('unit_sale_receipts'),('unit_sales'),
 ('organization_invitations'),('project_owner_capital_movements'),
 ('settlement_owner_capital_snapshots'),('project_owner_capital_closure_payments'),
 ('unit_sale_refunds'),('unit_sale_cancellations'),
 ('unit_reservation_deposit_application_reversals'),('unit_sale_reservation_links'),
 ('commercial_product_categories'),('commercial_products'),('commercial_warehouses'),
 ('commercial_stock_movements'),('subscription_payment_orders'),('paymob_duplicate_charge_alerts')
)
select e.table_name as missing_tenant_scope
from expected e
left join information_schema.columns c
  on c.table_schema='public' and c.table_name=e.table_name and c.column_name='organization_id'
where c.column_name is null
order by e.table_name;

-- 2) Public base tables without RLS.
select n.nspname as schema_name,c.relname as table_name
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind='r' and not c.relrowsecurity
order by c.relname;

-- 3) All public base table tenant coverage and RLS state.
select c.relname as table_name,
       exists(select 1 from information_schema.columns ic
              where ic.table_schema='public' and ic.table_name=c.relname
                and ic.column_name='organization_id') as has_organization_id,
       c.relrowsecurity as rls_enabled,
       c.relforcerowsecurity as rls_forced
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind='r'
order by c.relname;

-- 4) Organization table and membership bootstrap.
select
 (select count(*) from public.organizations) as organization_count,
 (select count(*) from public.organizations where legal_name='Mizan Doc' and display_name='Mizan Doc') as mizan_doc_matches,
 (select count(*) from public.organization_members where role='organization_owner' and status='active') as active_owners,
 (select count(*) from public.organization_members where role='operator' and status='active') as active_operators,
 (select count(*) from public.subscriptions where status='trialing' and trial_ends_at>now()) as active_trials;

-- 5) Legacy identity bridge and mapping to the new tenant.
select up.role as legacy_role, up.user_id,
       exists(select 1 from auth.users au where au.id=up.user_id) as auth_identity_exists,
       exists(select 1 from public.organization_members om
              where om.user_id=up.user_id
                and om.organization_id=(select id from public.organizations
                                        where legal_name='Mizan Doc' and display_name='Mizan Doc')
                and om.status='active'
                and om.role=case up.role when 'owner' then 'organization_owner'
                                         when 'operator' then 'operator' end) as mapped_to_mizan_doc
from public.user_profiles up
where up.role in ('owner','operator')
order by up.role;

-- 6) Tenant composite FK coverage: legacy-to-legacy and new-to-legacy references.
select src.relname as source_table,c.conname as constraint_name,
       dst.relname as target_table,pg_get_constraintdef(c.oid) as definition
from pg_constraint c
join pg_class src on src.oid=c.conrelid
join pg_namespace sn on sn.oid=src.relnamespace
join pg_class dst on dst.oid=c.confrelid
join pg_namespace dn on dn.oid=dst.relnamespace
where c.contype='f' and sn.nspname='public' and dn.nspname='public'
  and not (array_length(c.conkey,1)=2 and array_length(c.confkey,1)=2
           and exists(select 1 from pg_attribute a
                      where a.attrelid=src.oid and a.attname='organization_id' and not a.attisdropped)
           and exists(select 1 from pg_attribute a
                      where a.attrelid=dst.oid and a.attname='organization_id' and not a.attisdropped))
order by src.relname,c.conname;

-- 7) New-table RLS policy inventory.
select tablename,policyname,roles,cmd,qual,with_check
from pg_policies
where schemaname='public'
  and tablename=any(array[
    'organization_invitations','project_owner_capital_movements',
    'settlement_owner_capital_snapshots','project_owner_capital_closure_payments',
    'unit_sale_refunds','unit_sale_cancellations',
    'unit_reservation_deposit_application_reversals','unit_sale_reservation_links',
    'commercial_product_categories','commercial_products','commercial_warehouses',
    'commercial_stock_movements','subscription_payment_orders','paymob_duplicate_charge_alerts'
  ])
order by tablename,policyname;

-- 8) Views must execute with invoker privileges.
select c.relname as view_name,
       coalesce((to_jsonb(c)->>'reloptions') like '%security_invoker=true%',false) as security_invoker
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind='v'
order by c.relname;

-- 9) Financial ledger integrity (expected zero counts).
select
 (select count(*) from public.transactions t
  where not exists(select 1 from public.journal_entries je where je.transaction_id=t.id)
    and t.status='active') as active_transactions_without_journal,
 (select count(*) from public.journal_entries je
  where je.status='posted'
    and (select coalesce(sum(jl.debit),0) from public.journal_lines jl where jl.journal_entry_id=je.id)
      <> (select coalesce(sum(jl.credit),0) from public.journal_lines jl where jl.journal_entry_id=je.id)
 ) as unbalanced_posted_journals,
 (select count(*) from public.journal_entries je
  where je.status='posted'
    and not exists(select 1 from public.journal_lines jl where jl.journal_entry_id=je.id)
 ) as posted_journals_without_lines;

-- 10) Sensitive callable SECURITY DEFINER routines with explicit search_path.
select n.nspname as schema_name,p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as arguments,
       p.prosecdef as security_definer,
       coalesce(array_to_string(p.proconfig,','),'') as function_settings,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_can_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_can_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where p.prosecdef and n.nspname in ('public','private')
order by n.nspname,p.proname;

-- 11) New tables must have no unexpected direct write grants.
select table_name,privilege_type,grantee
from information_schema.role_table_grants
where table_schema='public'
  and table_name=any(array[
    'project_owner_capital_movements','settlement_owner_capital_snapshots',
    'project_owner_capital_closure_payments','unit_sale_refunds','unit_sale_cancellations',
    'unit_reservation_deposit_application_reversals','unit_sale_reservation_links',
    'commercial_stock_movements','subscription_payment_orders','paymob_duplicate_charge_alerts'
  ])
  and grantee in ('anon','authenticated')
  and privilege_type in ('INSERT','UPDATE','DELETE','TRUNCATE')
order by table_name,grantee,privilege_type;

-- 12) Legacy test data reset should leave the old ledger empty before launch.
select
 (select count(*) from public.accounts) as accounts,
 (select count(*) from public.projects) as projects,
 (select count(*) from public.people) as people,
 (select count(*) from public.transactions) as transactions,
 (select count(*) from public.journal_entries) as journal_entries,
 (select count(*) from public.journal_lines) as journal_lines;


-- 13) Tenant-assignment trigger coverage. Expected result: zero rows.
with expected(table_name) as (
 values
 ('accounts'),('agreements'),('audit_logs'),('journal_entries'),('journal_lines'),
 ('party_loss_ledger'),('party_loss_recovery_links'),('people'),
 ('project_closure_payments'),('project_closures'),('project_cost_entries'),
 ('project_settlements'),('project_units'),('projects'),
 ('settlement_agreement_snapshots'),('settlement_allocations'),('settlement_payments'),
 ('transaction_audit_log'),('transactions'),('unit_installment_allocations'),
 ('unit_installments'),('unit_reservation_deposit_applications'),
 ('unit_reservation_deposit_refunds'),('unit_reservation_deposits'),
 ('unit_reservations'),('unit_sale_receipts'),('unit_sales'),
 ('project_owner_capital_closure_payments')
)
select e.table_name as missing_tenant_assignment_trigger
from expected e
left join pg_class c on c.relname=e.table_name
left join pg_namespace n on n.oid=c.relnamespace and n.nspname='public'
where c.oid is not null
  and not exists (
    select 1 from pg_trigger t
    where t.tgrelid=c.oid and not t.tgisinternal
      and t.tgname='trg_assign_organization_id'
      and t.tgenabled <> 'D'
  )
order by e.table_name;

-- 14) Tenant helper inventory. Each function should exist in the private schema.
select expected.signature,
       to_regprocedure(expected.signature) is not null as exists
from (values
 ('private.current_organization_id()'),
 ('private.financial_record_organization_id(text,uuid)'),
 ('private.assign_financial_organization_id()'),
 ('private.has_financial_role(uuid,text[])'),
 ('private.require_current_organization()'),
 ('private.require_financial_record_org(text,uuid)')
) expected(signature)
order by expected.signature;
