-- MIZAN DOC — PRODUCTION CUTOVER PHASE 06: TENANT SECURITY FOR NEW TABLES
-- DRAFT ONLY. NOT EXECUTED.
-- Apply only after phases 01-05 on a restored Production clone.
-- This phase establishes tenant context helpers and least-privilege read/write
-- policies for the 14 new tenant tables. It does not expose direct ledger writes.

begin;
set local lock_timeout='10s';
set local statement_timeout='5min';

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

do $guard$
begin
  if to_regclass('public.organizations') is null
     or to_regclass('public.organization_members') is null
     or to_regclass('public.subscriptions') is null
     or to_regclass('public.organization_invitations') is null
     or to_regclass('public.project_owner_capital_movements') is null
     or to_regclass('public.settlement_owner_capital_snapshots') is null
     or to_regclass('public.project_owner_capital_closure_payments') is null
     or to_regclass('public.unit_sale_refunds') is null
     or to_regclass('public.unit_sale_cancellations') is null
     or to_regclass('public.unit_reservation_deposit_application_reversals') is null
     or to_regclass('public.unit_sale_reservation_links') is null
     or to_regclass('public.commercial_product_categories') is null
     or to_regclass('public.commercial_products') is null
     or to_regclass('public.commercial_warehouses') is null
     or to_regclass('public.commercial_stock_movements') is null
     or to_regclass('public.subscription_payment_orders') is null
     or to_regclass('public.paymob_duplicate_charge_alerts') is null then
    raise exception 'Phase 06 aborted: required control-plane or tenant tables missing';
  end if;
  if to_regprocedure('public.has_active_org_membership(uuid)') is null
     or to_regprocedure('public.has_org_role(uuid,text[])') is null
     or to_regprocedure('public.is_platform_admin()') is null then
    raise exception 'Phase 06 aborted: Phase 01 organization authorization helpers missing';
  end if;
end;
$guard$;

create or replace function private.current_organization_id()
returns uuid language plpgsql stable security definer
set search_path=public,private,pg_temp
as $$
declare
  v_header text;
  v_requested uuid;
  v_org uuid;
begin
  if auth.uid() is null then return null; end if;
  begin
    v_header := nullif((current_setting('request.headers',true)::jsonb->>'x-organization-id'),'');
  exception when others then
    v_header := null;
  end;
  if v_header is not null then
    begin v_requested:=v_header::uuid;
    exception when invalid_text_representation then return null;
    end;
    if public.has_active_org_membership(v_requested) then return v_requested; end if;
    return null;
  end if;
  select (array_agg(organization_id))[1] into v_org
  from public.organization_members
  where user_id=auth.uid() and status='active'
  having count(*)=1;
  return v_org;
end;
$$;

create or replace function private.has_financial_role(p_org uuid,p_roles text[])
returns boolean language sql stable security definer
set search_path=public,private,pg_temp
as $$
  select private.has_active_financial_access(p_org)
    and public.has_org_role(p_org,p_roles);
$$;

create or replace function private.has_active_financial_access(p_org uuid)
returns boolean language sql stable security definer
set search_path=public,private,pg_temp
as $$
  select coalesce(
    p_org is not null
    and public.has_active_org_membership(p_org)
    and exists (select 1 from public.organizations o where o.id=p_org and o.status='active')
    and exists (
      select 1 from (
        select s.status,s.trial_ends_at,s.current_period_end
        from public.subscriptions s
        where s.organization_id=p_org
        order by s.created_at desc,s.id desc limit 1
      ) current_subscription
      where (current_subscription.status='trialing' and current_subscription.trial_ends_at>now())
         or (current_subscription.status='active' and current_subscription.current_period_end>now())
         or (current_subscription.status='past_due' and current_subscription.current_period_end>now()-interval '7 days')
    ),false
  );
$$;

create or replace function private.current_user_email()
returns text language sql stable security definer
set search_path=auth,public,private,pg_temp
as $
  select lower(u.email) from auth.users u where u.id=(select auth.uid());
$;

revoke all on function private.current_organization_id() from public,anon;
revoke all on function private.has_financial_role(uuid,text[]) from public,anon;
revoke all on function private.has_active_financial_access(uuid) from public,anon;
revoke all on function private.current_user_email() from public,anon;
grant execute on function private.current_organization_id() to authenticated;
grant execute on function private.has_financial_role(uuid,text[]) to authenticated;
grant execute on function private.has_active_financial_access(uuid) to authenticated;
grant execute on function private.current_user_email() to authenticated;

-- No anonymous or authenticated direct access unless explicitly granted below.
revoke all on public.organization_invitations,
 public.project_owner_capital_movements,public.settlement_owner_capital_snapshots,
 public.project_owner_capital_closure_payments,public.unit_sale_refunds,
 public.unit_sale_cancellations,public.unit_reservation_deposit_application_reversals,
 public.unit_sale_reservation_links,public.commercial_product_categories,
 public.commercial_products,public.commercial_warehouses,public.commercial_stock_movements,
 public.subscription_payment_orders,public.paymob_duplicate_charge_alerts
from anon,authenticated;

alter table public.organization_invitations enable row level security;
alter table public.project_owner_capital_movements enable row level security;
alter table public.settlement_owner_capital_snapshots enable row level security;
alter table public.project_owner_capital_closure_payments enable row level security;
alter table public.unit_sale_refunds enable row level security;
alter table public.unit_sale_cancellations enable row level security;
alter table public.unit_reservation_deposit_application_reversals enable row level security;
alter table public.unit_sale_reservation_links enable row level security;
alter table public.commercial_product_categories enable row level security;
alter table public.commercial_products enable row level security;
alter table public.commercial_warehouses enable row level security;
alter table public.commercial_stock_movements enable row level security;
alter table public.subscription_payment_orders enable row level security;
alter table public.paymob_duplicate_charge_alerts enable row level security;

create policy organization_invitations_read_owner_or_invitee
on public.organization_invitations for select to authenticated
using (
  public.has_org_role(organization_id,array['organization_owner'])
  or public.is_platform_admin()
  or (
    invite_email=private.current_user_email()
    and accepted_at is null and revoked_at is null and expires_at>now()
  )
);

create policy project_owner_capital_movements_tenant_read
on public.project_owner_capital_movements for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));

create policy settlement_owner_capital_snapshots_tenant_read
on public.settlement_owner_capital_snapshots for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));

create policy project_owner_capital_closure_payments_tenant_read
on public.project_owner_capital_closure_payments for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));

create policy unit_sale_refunds_tenant_read
on public.unit_sale_refunds for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));

create policy unit_sale_cancellations_tenant_read
on public.unit_sale_cancellations for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));

create policy unit_reservation_app_reversals_tenant_read
on public.unit_reservation_deposit_application_reversals for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));

create policy unit_sale_reservation_links_tenant_read
on public.unit_sale_reservation_links for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));

create policy commercial_categories_read
on public.commercial_product_categories for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));
create policy commercial_categories_insert
on public.commercial_product_categories for insert to authenticated
with check (organization_id=private.current_organization_id()
  and private.has_financial_role(organization_id,array['organization_owner','accountant','operator']));
create policy commercial_categories_update
on public.commercial_product_categories for update to authenticated
using (organization_id=private.current_organization_id()
  and private.has_financial_role(organization_id,array['organization_owner','accountant','operator']))
with check (organization_id=private.current_organization_id()
  and private.has_financial_role(organization_id,array['organization_owner','accountant','operator']));

create policy commercial_products_read
on public.commercial_products for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));
create policy commercial_products_insert
on public.commercial_products for insert to authenticated
with check (organization_id=private.current_organization_id()
  and private.has_financial_role(organization_id,array['organization_owner','accountant','operator']));
create policy commercial_products_update
on public.commercial_products for update to authenticated
using (organization_id=private.current_organization_id()
  and private.has_financial_role(organization_id,array['organization_owner','accountant','operator']))
with check (organization_id=private.current_organization_id()
  and private.has_financial_role(organization_id,array['organization_owner','accountant','operator']));

create policy commercial_warehouses_read
on public.commercial_warehouses for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));
create policy commercial_warehouses_insert
on public.commercial_warehouses for insert to authenticated
with check (
  organization_id=private.current_organization_id()
  and private.has_financial_role(organization_id,array['organization_owner','accountant','operator'])
  and (
    project_id is null or exists (
      select 1 from public.projects p
      where p.id=commercial_warehouses.project_id
        and p.organization_id=commercial_warehouses.organization_id
        and p.project_type='commercial' and p.status='active'
    )
  )
);
create policy commercial_warehouses_update
on public.commercial_warehouses for update to authenticated
using (organization_id=private.current_organization_id()
  and private.has_financial_role(organization_id,array['organization_owner','accountant','operator']))
with check (
  organization_id=private.current_organization_id()
  and private.has_financial_role(organization_id,array['organization_owner','accountant','operator'])
  and (
    project_id is null or exists (
      select 1 from public.projects p
      where p.id=commercial_warehouses.project_id
        and p.organization_id=commercial_warehouses.organization_id
        and p.project_type='commercial' and p.status='active'
    )
  )
);

create policy commercial_stock_movements_read
on public.commercial_stock_movements for select to authenticated
using (organization_id=private.current_organization_id()
  and private.has_active_financial_access(organization_id));

create policy subscription_payment_orders_owner_read
on public.subscription_payment_orders for select to authenticated
using (exists (
  select 1 from public.organization_members m
  where m.organization_id=subscription_payment_orders.organization_id
    and m.user_id=auth.uid()
    and m.role='organization_owner' and m.status='active'
));

create policy paymob_duplicate_alerts_deny_client_access
on public.paymob_duplicate_charge_alerts for all to anon,authenticated
using (false) with check (false);

-- Grant only the operations represented by policies. No direct writes to ledgers,
-- stock movements, invitation acceptance, subscription orders, or Paymob alerts.
grant select on public.organization_invitations,
 public.project_owner_capital_movements,public.settlement_owner_capital_snapshots,
 public.project_owner_capital_closure_payments,public.unit_sale_refunds,
 public.unit_sale_cancellations,public.unit_reservation_deposit_application_reversals,
 public.unit_sale_reservation_links,public.commercial_product_categories,
 public.commercial_products,public.commercial_warehouses,public.commercial_stock_movements,
 public.subscription_payment_orders to authenticated;
grant insert,update on public.commercial_product_categories,public.commercial_products,
 public.commercial_warehouses to authenticated;

commit;
