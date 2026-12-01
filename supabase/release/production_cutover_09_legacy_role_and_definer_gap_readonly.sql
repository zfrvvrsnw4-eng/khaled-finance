-- MIZAN DOC — PHASE 09: PRODUCTION LEGACY ROLE / DEFINER GAP
-- READ-ONLY diagnostic. No DDL/DML or grants.
-- Run on Development and on the restored Production rehearsal clone.
-- Expected: Development's exposed public wrappers are SECURITY INVOKER; the
-- protected implementations live in private. Production's legacy schema is
-- expected to report the old public SECURITY DEFINER functions until ported.

-- A. Authenticated-callable public SECURITY DEFINER functions.
select p.proname,pg_get_function_identity_arguments(p.oid) as arguments,
       coalesce(array_to_string(p.proconfig,', '),'') as settings,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute,
       position('current_user_role' in lower(pg_get_functiondef(p.oid)))>0 as calls_role_helper,
       position('require_financial_record_org' in lower(pg_get_functiondef(p.oid)))>0 as has_record_scope_guard,
       position('require_current_organization' in lower(pg_get_functiondef(p.oid)))>0 as has_current_org_guard
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prosecdef
  and has_function_privilege('authenticated',p.oid,'EXECUTE')
order by p.proname,arguments;

-- B. Public current_user_role must be an invoker wrapper, never the old
-- SECURITY DEFINER reader of user_profiles.
select p.proname,p.prosecdef,
       coalesce(array_to_string(p.proconfig,', '),'') as settings,
       pg_get_functiondef(p.oid) as definition,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname='current_user_role';

-- C. Tenant-aware private role resolver must derive role from active
-- organization membership and verified organization context.
select p.proname,p.prosecdef,
       coalesce(array_to_string(p.proconfig,', '),'') as settings,
       pg_get_functiondef(p.oid) as definition,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private' and p.proname in
('current_user_role','current_organization_membership_role','current_organization_id',
 'require_current_organization','require_financial_record_org',
 'has_active_financial_access','has_financial_role')
order by p.proname;

-- D. Exposed public wrappers for sensitive functions must be invoker functions.
select p.proname,pg_get_function_identity_arguments(p.oid) as arguments,
       p.prosecdef as public_wrapper_is_security_definer,
       coalesce(array_to_string(p.proconfig,', '),'') as settings,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public'
and p.proname=any(array[
'approve_project_settlement','cancel_transaction','close_project_after_reconciliation',
'create_account_with_opening_balance','create_unit_installment_schedule','edit_transaction',
'post_journal_entry','prepare_project_settlement_v2','record_and_post_transaction',
'record_investor_settlement_payment','record_project_owner_closure_payment',
'record_project_owner_closure_payment','record_unit_reservation_deposit',
'record_unit_reservation_deposit_refund','record_unit_sale_receipt',
'record_unit_sale_refund','reverse_investor_settlement_payment',
'reverse_project_owner_closure_payment','reverse_project_owner_capital_closure_payment',
'cancel_unit_sale','record_unit_sale_refund','record_project_cost'
])
order by p.proname,arguments;

-- E. Organization membership role mapping for the retained legacy auth users.
select up.user_id,up.role as legacy_role,
       om.role as organization_role,om.status as membership_status,
       o.legal_name,o.display_name,
       exists(select 1 from auth.users au where au.id=up.user_id) as auth_user_exists
from public.user_profiles up
left join public.organization_members om on om.user_id=up.user_id
left join public.organizations o on o.id=om.organization_id
order by up.role,up.user_id;
