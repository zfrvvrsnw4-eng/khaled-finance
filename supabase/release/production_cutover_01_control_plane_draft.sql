-- MIZAN DOC — PRODUCTION CUTOVER PHASE 01: CONTROL PLANE
-- DRAFT ONLY. NOT EXECUTED.
-- Derived from the tested commercial-v2 development migration, not a blind migration replay.
-- Review exact production grants/policies and test on a restored Production clone first.
-- This phase creates control-plane objects only; it does not touch legacy financial rows.
-- Existing auth.users and public.user_profiles are intentionally preserved.

begin;

do $production_guard$
begin
  if to_regclass('public.user_profiles') is null then
    raise exception 'Mizan Doc cutover aborted: expected legacy public.user_profiles is missing';
  end if;
  if exists (
    select 1
    from unnest(array[
      'organizations','organization_members','platform_admins','subscription_plans',
      'subscriptions','billing_events','organization_settings','platform_audit_logs'
    ]::text[]) as expected(table_name)
    where to_regclass(format('public.%I',expected.table_name)) is not null
  ) then
    raise exception 'Mizan Doc cutover aborted: one or more control-plane objects already exist; reconcile before applying';
  end if;
  if (select count(*) from public.user_profiles where role='owner') <> 1
     or (select count(*) from public.user_profiles where role='operator') <> 1 then
    raise exception 'Mizan Doc cutover aborted: expected exactly one legacy owner and one operator profile';
  end if;
  if exists (
    select 1 from public.user_profiles up
    left join auth.users au on au.id=up.user_id
    where up.role in ('owner','operator') and au.id is null
  ) then
    raise exception 'Mizan Doc cutover aborted: owner/operator profile has no matching Auth user';
  end if;
end;
$production_guard$;

create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  legal_name text not null check (length(trim(legal_name)) between 2 and 200),
  display_name text not null check (length(trim(display_name)) between 2 and 120),
  country_code char(2) not null default 'EG',
  default_currency char(3) not null default 'EGP',
  timezone text not null default 'Africa/Cairo',
  status text not null default 'active'
    check (status in ('active','suspended','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.organization_members (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete restrict,
  role text not null check (role in ('organization_owner','accountant','operator','viewer')),
  status text not null default 'active' check (status in ('invited','active','suspended')),
  created_at timestamptz not null default now(),
  unique (organization_id, user_id),
  unique (organization_id, id)
);

create index if not exists organization_members_user_idx
  on public.organization_members(user_id, status);
create index if not exists organization_members_org_idx
  on public.organization_members(organization_id, status);

-- V1 onboarding permits one active organization owner account per login.
-- This also closes the concurrent double-trial race at the database level.
create unique index if not exists one_active_owned_organization_per_user
  on public.organization_members(user_id)
  where role = 'organization_owner' and status = 'active';

create table if not exists public.platform_admins (
  user_id uuid primary key references auth.users(id) on delete restrict,
  role text not null default 'owner' check (role in ('owner','support')),
  created_at timestamptz not null default now()
);

create table if not exists public.subscription_plans (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  billing_interval text not null check (billing_interval in ('month','year')),
  price_minor bigint not null default 0 check (price_minor >= 0),
  currency char(3) not null default 'EGP',
  limits jsonb not null default '{}'::jsonb,
  features jsonb not null default '{}'::jsonb,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null unique references public.organizations(id) on delete restrict,
  plan_id uuid not null references public.subscription_plans(id) on delete restrict,
  status text not null check (status in ('trialing','active','past_due','suspended','cancelled','expired')),
  trial_started_at timestamptz,
  trial_ends_at timestamptz,
  current_period_start timestamptz,
  current_period_end timestamptz,
  cancel_at_period_end boolean not null default false,
  provider text,
  provider_customer_id text,
  provider_subscription_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (status <> 'trialing') or
    (trial_started_at is not null and trial_ends_at = trial_started_at + interval '14 days')
  )
);

create index if not exists subscriptions_status_end_idx
  on public.subscriptions(status, trial_ends_at, current_period_end);

create table if not exists public.billing_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  provider text not null,
  provider_event_id text not null,
  event_type text not null,
  payload_hash text not null,
  processed_at timestamptz,
  created_at timestamptz not null default now(),
  unique(provider, provider_event_id)
);

create table if not exists public.organization_settings (
  organization_id uuid primary key references public.organizations(id) on delete restrict,
  settings jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.platform_audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_user_id uuid references auth.users(id) on delete restrict,
  action text not null,
  target_type text not null,
  target_id uuid,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- Helper functions are deliberately small, SECURITY DEFINER, and membership-scoped.
create or replace function public.is_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.platform_admins pa
    where pa.user_id = (select auth.uid())
  );
$$;

create or replace function public.has_active_org_membership(p_organization_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.organization_members om
    where om.organization_id = p_organization_id
      and om.user_id = (select auth.uid())
      and om.status = 'active'
  );
$$;

create or replace function public.has_org_role(p_organization_id uuid, p_roles text[])
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.organization_members om
    where om.organization_id = p_organization_id
      and om.user_id = (select auth.uid())
      and om.status = 'active'
      and om.role = any(p_roles)
  );
$$;

revoke all on function public.is_platform_admin() from public, anon;
revoke all on function public.has_active_org_membership(uuid) from public, anon;
revoke all on function public.has_org_role(uuid,text[]) from public, anon;
grant execute on function public.is_platform_admin() to authenticated;
grant execute on function public.has_active_org_membership(uuid) to authenticated;
grant execute on function public.has_org_role(uuid,text[]) to authenticated;

alter table public.organizations enable row level security;
alter table public.organization_members enable row level security;
alter table public.platform_admins enable row level security;
alter table public.subscription_plans enable row level security;
alter table public.subscriptions enable row level security;
alter table public.billing_events enable row level security;
alter table public.organization_settings enable row level security;
alter table public.platform_audit_logs enable row level security;

drop policy if exists organizations_read_member_or_admin on public.organizations;
create policy organizations_read_member_or_admin on public.organizations
for select to authenticated
using (public.has_active_org_membership(id) or public.is_platform_admin());

drop policy if exists organizations_update_owner_or_admin on public.organizations;
create policy organizations_update_owner_or_admin on public.organizations
for update to authenticated
using (public.has_org_role(id, array['organization_owner']) or public.is_platform_admin())
with check (public.has_org_role(id, array['organization_owner']) or public.is_platform_admin());

drop policy if exists org_members_read_member_or_admin on public.organization_members;
create policy org_members_read_member_or_admin on public.organization_members
for select to authenticated
using (user_id = (select auth.uid())
  or public.has_org_role(organization_id, array['organization_owner'])
  or public.is_platform_admin());

drop policy if exists org_members_manage_owner_or_admin on public.organization_members;
create policy org_members_manage_owner_or_admin on public.organization_members
for all to authenticated
using (public.has_org_role(organization_id, array['organization_owner']) or public.is_platform_admin())
with check (public.has_org_role(organization_id, array['organization_owner']) or public.is_platform_admin());

drop policy if exists platform_admins_read_self on public.platform_admins;
create policy platform_admins_read_self on public.platform_admins
for select to authenticated
using (user_id = (select auth.uid()));

drop policy if exists plans_read_active_or_admin on public.subscription_plans;
create policy plans_read_active_or_admin on public.subscription_plans
for select to authenticated
using (active or public.is_platform_admin());

drop policy if exists subscriptions_read_member_or_admin on public.subscriptions;
create policy subscriptions_read_member_or_admin on public.subscriptions
for select to authenticated
using (public.has_active_org_membership(organization_id) or public.is_platform_admin());

drop policy if exists subscriptions_admin_manage on public.subscriptions;
create policy subscriptions_admin_manage on public.subscriptions
for all to authenticated
using (public.is_platform_admin())
with check (public.is_platform_admin());

drop policy if exists billing_events_admin_only on public.billing_events;
create policy billing_events_admin_only on public.billing_events
for select to authenticated
using (public.is_platform_admin());

drop policy if exists settings_read_member_or_admin on public.organization_settings;
create policy settings_read_member_or_admin on public.organization_settings
for select to authenticated
using (public.has_active_org_membership(organization_id) or public.is_platform_admin());

drop policy if exists settings_update_owner_or_admin on public.organization_settings;
create policy settings_update_owner_or_admin on public.organization_settings
for all to authenticated
using (public.has_org_role(organization_id, array['organization_owner']) or public.is_platform_admin())
with check (public.has_org_role(organization_id, array['organization_owner']) or public.is_platform_admin());

drop policy if exists platform_audit_admin_read on public.platform_audit_logs;
create policy platform_audit_admin_read on public.platform_audit_logs
for select to authenticated
using (public.is_platform_admin());

-- Trial duration is fixed by the database, not by browser input.
insert into public.subscription_plans
  (code, name, billing_interval, price_minor, currency, limits, features, active)
values
  ('trial', '14-day trial', 'month', 0, 'EGP',
   '{"users":2,"projects":3}'::jsonb,
   '{"accounting":true,"investments":true,"reports":true}'::jsonb,
   true)
on conflict (code) do nothing;

create or replace function public.create_customer_organization(
  p_legal_name text,
  p_display_name text
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_org_id uuid;
  v_trial_plan_id uuid;
  v_now timestamptz := clock_timestamp();
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  if length(trim(coalesce(p_legal_name,''))) not between 2 and 200
     or length(trim(coalesce(p_display_name,''))) not between 2 and 120 then
    raise exception 'Invalid organization name' using errcode = '22023';
  end if;

  if exists (
    select 1 from public.organization_members
    where user_id = v_user_id
      and role = 'organization_owner'
      and status = 'active'
  ) then
    raise exception 'An active owned organization already exists for this account'
      using errcode = '23505';
  end if;

  select id into v_trial_plan_id
  from public.subscription_plans
  where code = 'trial' and active = true;

  if v_trial_plan_id is null then
    raise exception 'Trial plan is not configured';
  end if;

  insert into public.organizations(legal_name, display_name)
  values (trim(p_legal_name), trim(p_display_name))
  returning id into v_org_id;

  insert into public.organization_members(organization_id, user_id, role, status)
  values (v_org_id, v_user_id, 'organization_owner', 'active');

  insert into public.organization_settings(organization_id)
  values (v_org_id);

  insert into public.subscriptions(
    organization_id, plan_id, status, trial_started_at, trial_ends_at
  ) values (
    v_org_id, v_trial_plan_id, 'trialing', v_now, v_now + interval '14 days'
  );

  return v_org_id;
end;
$$;

revoke all on function public.create_customer_organization(text,text) from public, anon;
grant execute on function public.create_customer_organization(text,text) to authenticated;

-- No direct client-side creation of organizations, subscriptions, billing events,
-- platform-admin grants, or platform audit records. Creation is through the RPC.
revoke insert, delete on public.organizations from anon, authenticated;
revoke insert, update, delete on public.platform_admins from anon, authenticated;
revoke insert, update, delete on public.subscription_plans from anon, authenticated;
revoke insert, update, delete on public.subscriptions from anon, authenticated;
revoke insert, update, delete on public.billing_events from anon, authenticated;
revoke insert, update, delete on public.platform_audit_logs from anon, authenticated;
revoke insert, delete on public.organization_settings from anon, authenticated;


-- Bootstrap the first tenant and map the two existing authenticated identities.
-- No new Auth users are created. The old financial test rows are handled separately.
do $mizan_doc_bootstrap$
declare
  v_org_id uuid;
  v_trial_plan_id uuid;
begin
  if (select count(*) from public.organizations where legal_name='Mizan Doc' and display_name='Mizan Doc') > 0 then
    raise exception 'Mizan Doc organization already exists; refusing duplicate bootstrap';
  end if;

  insert into public.organizations(legal_name,display_name,country_code,default_currency,timezone,status)
  values('Mizan Doc','Mizan Doc','EG','EGP','Africa/Cairo','active')
  returning id into v_org_id;

  insert into public.organization_members(organization_id,user_id,role,status)
  select v_org_id, up.user_id,
         case up.role when 'owner' then 'organization_owner' when 'operator' then 'operator' end,
         'active'
  from public.user_profiles up
  where up.role in ('owner','operator');

  if (select count(*) from public.organization_members where organization_id=v_org_id and status='active') <> 2
     or not exists(select 1 from public.organization_members where organization_id=v_org_id and role='organization_owner')
     or not exists(select 1 from public.organization_members where organization_id=v_org_id and role='operator') then
    raise exception 'Mizan Doc bootstrap failed to map exactly one owner and one operator';
  end if;

  insert into public.organization_settings(organization_id,settings)
  values(v_org_id,'{}'::jsonb);

  select id into v_trial_plan_id from public.subscription_plans
  where code='trial' and active=true;
  if v_trial_plan_id is null then
    raise exception 'Active trial plan is missing; cannot initialize organization subscription';
  end if;

  insert into public.subscriptions(
    organization_id,plan_id,status,trial_started_at,trial_ends_at
  ) values (
    v_org_id,v_trial_plan_id,'trialing',clock_timestamp(),clock_timestamp()+interval '14 days'
  );
end;
$mizan_doc_bootstrap$;

commit;
