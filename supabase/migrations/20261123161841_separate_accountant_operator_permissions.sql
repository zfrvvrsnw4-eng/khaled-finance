-- Give accountant and operator distinct least-privilege roles.
-- Owner: full organization control. Accountant: accounts, agreements, settlements and corrections.
-- Operator: operational data entry and transaction recording, but not account/agreement/settlement administration.

begin;

create or replace function private.current_organization_membership_role()
returns text
language sql
stable
security definer
set search_path = pg_catalog, public, private, pg_temp
as $function$
  select om.role
  from public.organization_members om
  where om.organization_id = private.current_organization_id()
    and om.user_id = (select auth.uid())
    and om.status = 'active'
  limit 1;
$function$;

revoke all on function private.current_organization_membership_role() from public, anon;
grant execute on function private.current_organization_membership_role() to authenticated;

do $role_function_migration$
declare
  v_def text;
  v_old text;
begin
  -- Account creation: owner/accountant only; non-zero opening balances remain owner-only.
  v_def := pg_get_functiondef('private.create_account_with_opening_balance(text,text,uuid,uuid,text,numeric,text)'::regprocedure);
  v_old := 'v_role := COALESCE(public.current_user_role(), '''');';
  if position(v_old in v_def) = 0 then raise exception 'Account role assignment anchor not found'; end if;
  v_def := replace(v_def, v_old, 'v_role := COALESCE(private.current_organization_membership_role(), '''');');
  v_old := 'v_role NOT IN (''owner'', ''operator'')';
  if position(v_old in v_def) = 0 then raise exception 'Account role allow-list anchor not found'; end if;
  v_def := replace(v_def, v_old, 'v_role NOT IN (''organization_owner'', ''accountant'')');
  v_old := 'v_role <> ''owner''';
  if position(v_old in v_def) = 0 then raise exception 'Opening balance owner-only anchor not found'; end if;
  v_def := replace(v_def, v_old, 'v_role <> ''organization_owner''');
  execute v_def;

  -- Transaction edits are accountant/owner work; operators can create new transactions only.
  v_def := pg_get_functiondef('private.edit_transaction(uuid,text,numeric,timestamp with time zone,text,uuid,uuid,uuid,uuid,text,uuid)'::regprocedure);
  v_old := 'COALESCE(public.current_user_role(), '''')';
  if position(v_old in v_def) = 0 then raise exception 'Edit transaction role helper anchor not found'; end if;
  v_def := replace(v_def, v_old, 'COALESCE(private.current_organization_membership_role(), '''')');
  v_old := 'NOT IN (''owner'', ''operator'')';
  if position(v_old in v_def) = 0 then raise exception 'Edit transaction role allow-list anchor not found'; end if;
  v_def := replace(v_def, v_old, 'NOT IN (''organization_owner'', ''accountant'')');
  execute v_def;

  -- Settlement preparation and installment schedules are accountant/owner tasks.
  v_def := pg_get_functiondef('private.prepare_project_settlement_v2(uuid)'::regprocedure);
  v_old := 'COALESCE(public.current_user_role(), '''')';
  if position(v_old in v_def) = 0 then raise exception 'Settlement role helper anchor not found'; end if;
  v_def := replace(v_def, v_old, 'COALESCE(private.current_organization_membership_role(), '''')');
  v_old := 'NOT IN (''owner'', ''operator'')';
  if position(v_old in v_def) = 0 then raise exception 'Settlement role allow-list anchor not found'; end if;
  v_def := replace(v_def, v_old, 'NOT IN (''organization_owner'', ''accountant'')');
  execute v_def;

  v_def := pg_get_functiondef('private.create_unit_installment_schedule(uuid,integer,date)'::regprocedure);
  v_old := 'coalesce(public.current_user_role(),'''') not in (''owner'',''operator'')';
  if position(v_old in v_def) = 0 then raise exception 'Installment schedule role anchor not found'; end if;
  v_def := replace(v_def, v_old, 'coalesce(private.current_organization_membership_role(),'''') not in (''organization_owner'',''accountant'')');
  execute v_def;

  -- Deposit refunds require accountant/owner authorization; operators may still record deposits and receipts.
  v_def := pg_get_functiondef('private.record_unit_reservation_deposit_refund(uuid,uuid,numeric,timestamp with time zone,text,uuid)'::regprocedure);
  v_old := 'coalesce(public.current_user_role(),'''') not in (''owner'',''operator'')';
  if position(v_old in v_def) = 0 then raise exception 'Deposit refund role anchor not found'; end if;
  v_def := replace(v_def, v_old, 'coalesce(private.current_organization_membership_role(),'''') not in (''organization_owner'',''accountant'')');
  execute v_def;
end;
$role_function_migration$;

-- Operators may manage operational records, but not chart of accounts, investor agreements or settlement drafts.
alter policy accounts_tenant_update on public.accounts
  using (
    organization_id = private.current_organization_id()
    and private.has_financial_role(organization_id, array['organization_owner','accountant'])
  )
  with check (
    organization_id = private.current_organization_id()
    and private.has_financial_role(organization_id, array['organization_owner','accountant'])
  );

alter policy agreements_tenant_insert on public.agreements
  with check (
    organization_id = private.current_organization_id()
    and private.has_financial_role(organization_id, array['organization_owner','accountant'])
  );

alter policy agreements_tenant_update on public.agreements
  using (
    organization_id = private.current_organization_id()
    and private.has_financial_role(organization_id, array['organization_owner','accountant'])
  )
  with check (
    organization_id = private.current_organization_id()
    and private.has_financial_role(organization_id, array['organization_owner','accountant'])
  );

alter policy project_settlements_tenant_insert on public.project_settlements
  with check (
    organization_id = private.current_organization_id()
    and private.has_financial_role(organization_id, array['organization_owner','accountant'])
    and status = 'draft'
  );

commit;
