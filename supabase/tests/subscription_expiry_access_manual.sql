-- Run ONLY against khaled-finance-commercial-dev.
-- Verifies subscription expiry/grace-period access at the database boundary.
-- All Auth, organization, membership, and subscription fixtures roll back.
begin;

create temp table subscription_access_qa(
  test text primary key,
  result boolean,
  expected boolean
);

do $qa$
declare
  v_user uuid := gen_random_uuid();
  v_org uuid;
  v_plan uuid;
  v_ok boolean;
begin
  select id into v_plan
  from public.subscription_plans
  where code='professional_monthly' and active
  limit 1;
  if v_plan is null then
    raise exception 'Professional plan missing';
  end if;

  insert into auth.users(
    id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,
    created_at,updated_at,is_sso_user,is_anonymous
  )
  values(
    v_user,'authenticated','authenticated',
    'subscription-expiry-'||replace(v_user::text,'-','')||'@kfinvalid.test',
    now(),'{}','{}',now(),now(),false,false
  );

  insert into public.organizations(
    legal_name,display_name,country_code,default_currency,timezone,status
  )
  values(
    'QA Subscription Expiry Check','QA Subscription Expiry Check',
    'EG','EGP','Africa/Cairo','active'
  )
  returning id into v_org;

  insert into public.subscriptions(
    organization_id,plan_id,status,trial_started_at,trial_ends_at
  )
  values(v_org,v_plan,'trialing',now(),now()+interval '14 days');

  insert into public.organization_members(organization_id,user_id,role,status)
  values(v_org,v_user,'viewer','active');

  perform set_config('request.jwt.claim.sub',v_user::text,true);
  perform set_config(
    'request.jwt.claims',
    jsonb_build_object('sub',v_user::text,'role','authenticated')::text,
    true
  );

  select private.has_active_financial_access(v_org) into v_ok;
  insert into subscription_access_qa values('active_trial_allows_access',v_ok,true);

  update public.subscriptions
  set trial_started_at=now()-interval '15 days',
      trial_ends_at=(now()-interval '15 days')+interval '14 days'
  where organization_id=v_org;
  select private.has_active_financial_access(v_org) into v_ok;
  insert into subscription_access_qa values('expired_trial_denies_access',v_ok,false);

  update public.subscriptions
  set status='active',
      current_period_start=now()-interval '1 day',
      current_period_end=now()+interval '1 day'
  where organization_id=v_org;
  select private.has_active_financial_access(v_org) into v_ok;
  insert into subscription_access_qa values('active_paid_period_allows_access',v_ok,true);

  update public.subscriptions
  set current_period_end=now()-interval '1 second'
  where organization_id=v_org;
  select private.has_active_financial_access(v_org) into v_ok;
  insert into subscription_access_qa values('expired_paid_period_denies_access',v_ok,false);

  update public.subscriptions
  set status='past_due',current_period_end=now()-interval '6 days'
  where organization_id=v_org;
  select private.has_active_financial_access(v_org) into v_ok;
  insert into subscription_access_qa values('past_due_within_grace_allows_access',v_ok,true);

  update public.subscriptions
  set current_period_end=now()-interval '8 days'
  where organization_id=v_org;
  select private.has_active_financial_access(v_org) into v_ok;
  insert into subscription_access_qa values('past_due_after_grace_denies_access',v_ok,false);

  update public.subscriptions
  set status='cancelled',current_period_end=now()+interval '30 days'
  where organization_id=v_org;
  select private.has_active_financial_access(v_org) into v_ok;
  insert into subscription_access_qa values('cancelled_subscription_denies_access',v_ok,false);
end;
$qa$;

do $qa$
declare
  v_failures text;
begin
  select string_agg(test,', ' order by test)
  into v_failures
  from subscription_access_qa
  where result is distinct from expected;

  if v_failures is not null then
    raise exception 'Subscription access QA failed: %',v_failures;
  end if;
end;
$qa$;

select test,result,expected,'PASS' as status
from subscription_access_qa
order by test;

rollback;
