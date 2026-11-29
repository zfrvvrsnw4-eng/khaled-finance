begin;

-- Commercial subscription pricing and server-enforced plan entitlements.
-- Development/Preview only. Prices are stored in minor currency units (piastres).
insert into public.subscription_plans
  (code, name, billing_interval, price_minor, currency, limits, features, active)
values
  ('starter_monthly', 'Starter', 'month', 99900, 'EGP',
   '{"users":3,"projects":5}'::jsonb,
   '{"accounting":true,"projects":true,"reports":true,"investments":false,"real_estate":false,"advanced_reports":false,"team_management":true,"audit_log":true,"priority_support":false,"onboarding_support":false}'::jsonb, true),
  ('professional_monthly', 'Professional', 'month', 199900, 'EGP',
   '{"users":10,"projects":30}'::jsonb,
   '{"accounting":true,"projects":true,"reports":true,"investments":true,"real_estate":true,"advanced_reports":true,"team_management":true,"audit_log":true,"priority_support":false,"onboarding_support":false}'::jsonb, true),
  ('business_monthly', 'Business', 'month', 299900, 'EGP',
   '{"users":25,"projects":100}'::jsonb,
   '{"accounting":true,"projects":true,"reports":true,"investments":true,"real_estate":true,"advanced_reports":true,"team_management":true,"audit_log":true,"priority_support":true,"onboarding_support":true}'::jsonb, true),
  ('starter_yearly', 'Starter', 'year', 999000, 'EGP',
   '{"users":3,"projects":5}'::jsonb,
   '{"accounting":true,"projects":true,"reports":true,"investments":false,"real_estate":false,"advanced_reports":false,"team_management":true,"audit_log":true,"priority_support":false,"onboarding_support":false}'::jsonb, true),
  ('professional_yearly', 'Professional', 'year', 1999000, 'EGP',
   '{"users":10,"projects":30}'::jsonb,
   '{"accounting":true,"projects":true,"reports":true,"investments":true,"real_estate":true,"advanced_reports":true,"team_management":true,"audit_log":true,"priority_support":false,"onboarding_support":false}'::jsonb, true),
  ('business_yearly', 'Business', 'year', 2999000, 'EGP',
   '{"users":25,"projects":100}'::jsonb,
   '{"accounting":true,"projects":true,"reports":true,"investments":true,"real_estate":true,"advanced_reports":true,"team_management":true,"audit_log":true,"priority_support":true,"onboarding_support":true}'::jsonb, true)
on conflict (code) do update set
  name = excluded.name,
  billing_interval = excluded.billing_interval,
  price_minor = excluded.price_minor,
  currency = excluded.currency,
  limits = excluded.limits,
  features = excluded.features,
  active = excluded.active;

-- Retire the old generic zero-price placeholders. Existing trial subscriptions remain unchanged.
update public.subscription_plans
set active = false
where code in ('monthly', 'yearly');

create or replace function private.enforce_project_plan_entitlements()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_limits jsonb;
  v_features jsonb;
  v_status text;
  v_trial_end timestamptz;
  v_period_end timestamptz;
  v_count bigint;
  v_limit integer;
begin
  perform 1 from public.subscriptions
   where organization_id = new.organization_id
   for update;

  select p.limits, p.features, s.status, s.trial_ends_at, s.current_period_end
    into v_limits, v_features, v_status, v_trial_end, v_period_end
  from public.subscriptions s
  join public.subscription_plans p on p.id = s.plan_id
  where s.organization_id = new.organization_id
  order by s.created_at desc, s.id desc
  limit 1;

  if not found then
    raise exception 'A valid subscription is required before creating projects' using errcode = '23514';
  end if;
  if not (
    (v_status = 'trialing' and v_trial_end > now()) or
    (v_status = 'active' and v_period_end > now()) or
    (v_status = 'past_due' and v_period_end > now() - interval '7 days')
  ) then
    raise exception 'Subscription is not entitled to create projects' using errcode = '23514';
  end if;

  if new.project_type = 'real_estate' and coalesce((v_features->>'real_estate')::boolean, false) is not true then
    raise exception 'Your subscription plan does not include real-estate management' using errcode = '23514';
  end if;

  v_limit := coalesce((v_limits->>'projects')::integer, 0);
  if v_limit < 1 then
    raise exception 'Project limit is not configured for this subscription' using errcode = '23514';
  end if;

  select count(*) into v_count
  from public.projects p
  where p.organization_id = new.organization_id
    and (tg_op = 'INSERT' or p.id <> new.id);

  if v_count >= v_limit then
    raise exception 'Project limit reached for your subscription plan (maximum % projects)', v_limit using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_project_plan_entitlements on public.projects;
create trigger enforce_project_plan_entitlements
before insert or update of organization_id, project_type on public.projects
for each row execute function private.enforce_project_plan_entitlements();

create or replace function private.enforce_member_plan_limit()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_limit integer;
  v_count bigint;
begin
  if new.status <> 'active' then return new; end if;
  perform 1 from public.subscriptions where organization_id = new.organization_id for update;
  select coalesce((p.limits->>'users')::integer, 0)
    into v_limit
  from public.subscriptions s
  join public.subscription_plans p on p.id = s.plan_id
  where s.organization_id = new.organization_id
    and (
      (s.status = 'trialing' and s.trial_ends_at > now()) or
      (s.status = 'active' and s.current_period_end > now()) or
      (s.status = 'past_due' and s.current_period_end > now() - interval '7 days')
    )
  order by s.created_at desc, s.id desc
  limit 1;
  if coalesce(v_limit, 0) < 1 then
    raise exception 'A valid subscription is required to add organization members' using errcode = '23514';
  end if;
  select count(*) into v_count from public.organization_members
   where organization_id = new.organization_id and status = 'active'
     and (tg_op = 'INSERT' or id <> new.id);
  if v_count >= v_limit then
    raise exception 'User limit reached for your subscription plan (maximum % users)', v_limit using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_member_plan_limit on public.organization_members;
create trigger enforce_member_plan_limit
before insert or update of status, organization_id on public.organization_members
for each row execute function private.enforce_member_plan_limit();

create or replace function private.enforce_invitation_plan_limit()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_limit integer;
  v_active bigint;
  v_pending bigint;
begin
  if new.accepted_at is not null or new.revoked_at is not null or new.expires_at <= now() then
    return new;
  end if;
  perform 1 from public.subscriptions where organization_id = new.organization_id for update;
  select coalesce((p.limits->>'users')::integer, 0)
    into v_limit
  from public.subscriptions s
  join public.subscription_plans p on p.id = s.plan_id
  where s.organization_id = new.organization_id
    and (
      (s.status = 'trialing' and s.trial_ends_at > now()) or
      (s.status = 'active' and s.current_period_end > now()) or
      (s.status = 'past_due' and s.current_period_end > now() - interval '7 days')
    )
  order by s.created_at desc, s.id desc
  limit 1;
  if coalesce(v_limit, 0) < 1 then
    raise exception 'A valid subscription is required to invite organization members' using errcode = '23514';
  end if;
  select count(*) into v_active from public.organization_members
   where organization_id = new.organization_id and status = 'active';
  select count(distinct lower(invite_email)) into v_pending
  from public.organization_invitations
  where organization_id = new.organization_id
    and accepted_at is null and revoked_at is null and expires_at > now()
    and lower(invite_email) <> lower(new.invite_email);
  if v_active + v_pending >= v_limit then
    raise exception 'User limit reached for your subscription plan (maximum % users including pending invitations)', v_limit using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_invitation_plan_limit on public.organization_invitations;
create trigger enforce_invitation_plan_limit
before insert or update of organization_id, invite_email, accepted_at, revoked_at, expires_at
on public.organization_invitations
for each row execute function private.enforce_invitation_plan_limit();

create or replace function private.enforce_investment_feature()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_org_id uuid;
  v_enabled boolean;
begin
  if new.transaction_type not in ('investment', 'withdrawal', 'profit', 'loss') then
    return new;
  end if;
  select organization_id into v_org_id
  from public.projects where id = new.project_id;
  if v_org_id is null then
    raise exception 'An organization project is required for investment transactions' using errcode = '23514';
  end if;
  select coalesce((p.features->>'investments')::boolean, false) into v_enabled
  from public.subscriptions s
  join public.subscription_plans p on p.id = s.plan_id
  where s.organization_id = v_org_id
    and (
      (s.status = 'trialing' and s.trial_ends_at > now()) or
      (s.status = 'active' and s.current_period_end > now()) or
      (s.status = 'past_due' and s.current_period_end > now() - interval '7 days')
    )
  order by s.created_at desc, s.id desc
  limit 1;
  if coalesce(v_enabled, false) is not true then
    raise exception 'Your subscription plan does not include investment management' using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_investment_feature on public.transactions;
create trigger enforce_investment_feature
before insert or update of transaction_type, project_id on public.transactions
for each row execute function private.enforce_investment_feature();

revoke all on function private.enforce_project_plan_entitlements() from public, anon, authenticated;
revoke all on function private.enforce_member_plan_limit() from public, anon, authenticated;
revoke all on function private.enforce_invitation_plan_limit() from public, anon, authenticated;
revoke all on function private.enforce_investment_feature() from public, anon, authenticated;

commit;
