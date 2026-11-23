-- Enforce subscription entitlement at the database boundary.
-- Organization and subscription metadata remain readable to members so owners can renew.
-- Financial data and financial writes require an active subscription (with a 7-day past-due grace period).

begin;

create or replace function private.has_active_financial_access(p_organization_id uuid)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, private, pg_temp
as $function$
  select coalesce(
    p_organization_id is not null
    and private.has_active_org_membership(p_organization_id)
    and exists (
      select 1
      from public.organizations o
      where o.id = p_organization_id
        and o.status = 'active'
    )
    and exists (
      select 1
      from (
        select s.status, s.trial_ends_at, s.current_period_end
        from public.subscriptions s
        where s.organization_id = p_organization_id
        order by s.created_at desc, s.id desc
        limit 1
      ) current_subscription
      where
        (current_subscription.status = 'trialing'
          and current_subscription.trial_ends_at > now())
        or
        (current_subscription.status = 'active'
          and current_subscription.current_period_end > now())
        or
        (current_subscription.status = 'past_due'
          and current_subscription.current_period_end > now() - interval '7 days')
    ),
    false
  );
$function$;

revoke all on function private.has_active_financial_access(uuid) from public, anon;
grant execute on function private.has_active_financial_access(uuid) to authenticated;

create or replace function private.has_financial_role(
  p_organization_id uuid,
  p_roles text[]
)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, private, pg_temp
as $function$
  select private.has_active_financial_access(p_organization_id)
     and private.has_org_role(p_organization_id, p_roles);
$function$;

revoke all on function private.has_financial_role(uuid, text[]) from public, anon;
grant execute on function private.has_financial_role(uuid, text[]) to authenticated;

-- Replace membership-only checks with subscription-aware checks on financial tables.
do $policy_migration$
declare
  v_policy record;
  v_using text;
  v_check text;
  v_sql text;
begin
  for v_policy in
    select schemaname, tablename, policyname, qual, with_check
    from pg_policies
    where schemaname = 'public'
      and tablename = any (array[
        'accounts',
        'agreements',
        'audit_logs',
        'journal_entries',
        'journal_lines',
        'people',
        'party_loss_ledger',
        'party_loss_recovery_links',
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
      ])
  loop
    v_using := v_policy.qual;
    v_check := v_policy.with_check;

    if v_using is not null then
      v_using := replace(v_using, 'private.has_active_org_membership', 'private.has_active_financial_access');
      v_using := replace(v_using, 'private.has_org_role', 'private.has_financial_role');
    end if;

    if v_check is not null then
      v_check := replace(v_check, 'private.has_active_org_membership', 'private.has_active_financial_access');
      v_check := replace(v_check, 'private.has_org_role', 'private.has_financial_role');
    end if;

    v_sql := format('alter policy %I on %I.%I', v_policy.policyname, v_policy.schemaname, v_policy.tablename);
    if v_using is not null then
      v_sql := v_sql || format(' using (%s)', v_using);
    end if;
    if v_check is not null then
      v_sql := v_sql || format(' with check (%s)', v_check);
    end if;
    execute v_sql;
  end loop;
end;
$policy_migration$;

create or replace function private.require_current_organization()
returns uuid
language plpgsql
stable
security definer
set search_path = public, private, pg_temp
as $function$
declare
  v_org uuid := private.current_organization_id();
begin
  if v_org is null then
    raise exception 'A verified active organization context is required'
      using errcode = '42501';
  end if;

  if not private.has_active_financial_access(v_org) then
    raise exception 'A valid subscription is required to access financial data'
      using errcode = '42501';
  end if;

  if not private.has_org_role(v_org, array['organization_owner','accountant','operator']) then
    raise exception 'Financial write permission required'
      using errcode = '42501';
  end if;

  return v_org;
end;
$function$;

commit;
