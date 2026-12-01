-- MIZAN DOC — PHASE 08: LEGACY RPC/TRIGGER REVIEW
-- READ-ONLY ONLY. No DDL/DML, no grants, no writes.
-- Run on the Development reference and on the restored Production rehearsal clone.
-- Compare the two outputs before approving any legacy RPC port.

-- A. Financial RPC signatures, security mode, search_path and role exposure.
select n.nspname as schema_name,
       p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as arguments,
       p.prosecdef as security_definer,
       coalesce(array_to_string(p.proconfig,', '),'') as function_settings,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute,
       has_function_privilege('service_role',p.oid,'EXECUTE') as service_role_execute
from pg_proc p
join pg_namespace n on n.oid=p.pronamespace
where n.nspname in ('public','private')
  and p.proname = any(array[
    'record_and_post_transaction','edit_transaction','cancel_transaction',
    'reverse_transaction_journal','post_journal_entry',
    'prepare_project_settlement','approve_project_settlement',
    'record_investor_settlement_payment','reverse_investor_settlement_payment',
    'record_unit_sale_receipt','record_unit_sale_refund','cancel_unit_sale',
    'record_commercial_stock_movement','record_project_owner_capital_movement',
    'record_project_owner_capital_closure_payment'
  ])
order by p.proname,arguments,n.nspname;

-- B. Legacy helper functions that enforce organization scope and subscription.
select n.nspname,p.proname,pg_get_function_identity_arguments(p.oid) as arguments,
       p.prosecdef,coalesce(array_to_string(p.proconfig,', '),'') as function_settings,
       pg_get_functiondef(p.oid) as definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private'
  and p.proname = any(array[
    'current_organization_id','require_current_organization',
    'financial_record_organization_id','require_financial_record_org',
    'assign_financial_organization_id','has_active_org_membership',
    'has_org_role','has_financial_role','has_active_financial_access'
  ])
order by p.proname;

-- C. Triggers attached to the legacy tables that receive organization_id
-- automatically or enforce financial/business lifecycle rules.
select event_object_table as table_name,trigger_name,event_manipulation,
       action_timing,action_orientation,action_statement
from information_schema.triggers
where trigger_schema='public'
  and event_object_table = any(array[
    'accounts','agreements','transactions','journal_entries','journal_lines',
    'transaction_audit_log','project_settlements','settlement_allocations',
    'settlement_agreement_snapshots','settlement_payments','party_loss_ledger',
    'party_loss_recovery_links','project_closures','project_closure_payments',
    'project_cost_entries','project_units','unit_sales','unit_installments',
    'unit_installment_allocations','unit_sale_receipts','unit_reservations',
    'unit_reservation_deposits','unit_reservation_deposit_refunds',
    'unit_reservation_deposit_applications'
  ])
order by event_object_table,trigger_name,event_manipulation;

-- D. Tenant assignment triggers expected on all 27 legacy tables.
with expected(table_name) as (
 values ('accounts'),('agreements'),('audit_logs'),('journal_entries'),('journal_lines'),
 ('party_loss_ledger'),('party_loss_recovery_links'),('people'),('project_closure_payments'),
 ('project_closures'),('project_cost_entries'),('project_settlements'),('project_units'),
 ('projects'),('settlement_agreement_snapshots'),('settlement_allocations'),
 ('settlement_payments'),('transaction_audit_log'),('transactions'),
 ('unit_installment_allocations'),('unit_installments'),
 ('unit_reservation_deposit_applications'),('unit_reservation_deposit_refunds'),
 ('unit_reservation_deposits'),('unit_reservations'),('unit_sale_receipts'),('unit_sales')
)
select e.table_name as missing_org_assignment_trigger
from expected e
where not exists (
 select 1 from information_schema.triggers t
 where t.trigger_schema='public' and t.event_object_table=e.table_name
   and t.trigger_name='trg_assign_organization_id'
);

-- E. Tenant helper/RPC functions must not be callable by anon.
select n.nspname,p.proname,pg_get_function_identity_arguments(p.oid) as arguments
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname in ('public','private') and p.prosecdef
  and has_function_privilege('anon',p.oid,'EXECUTE')
order by n.nspname,p.proname;

-- F. Public RPCs that are unavailable to authenticated clients; review against
-- the frontend's actual call path (direct RPC versus trusted Edge Function).
select p.proname,pg_get_function_identity_arguments(p.oid) as arguments,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute,
       has_function_privilege('service_role',p.oid,'EXECUTE') as service_role_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public'
  and p.proname = any(array[
    'record_and_post_transaction','prepare_project_settlement',
    'approve_project_settlement','record_investor_settlement_payment',
    'record_unit_sale_receipt','record_unit_sale_refund','cancel_unit_sale',
    'record_commercial_stock_movement'
  ])
  and not has_function_privilege('authenticated',p.oid,'EXECUTE')
order by p.proname,arguments;

-- G. View security posture: all public views should be invoker-secured or
-- have no client grants and live outside the exposed API surface.
select c.relname as view_name,
       coalesce(c.reloptions::text like '%security_invoker=true%',false) as security_invoker,
       has_table_privilege('anon',c.oid,'SELECT') as anon_select,
       has_table_privilege('authenticated',c.oid,'SELECT') as authenticated_select
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind='v'
order by c.relname;
