-- Run ONLY against khaled-finance-commercial-dev.
-- Verifies subscription expiry and financial-access grace-period enforcement.
-- Uses one synthetic QA user and one isolated organization; all changes are rolled back.
begin;

create temp table subscription_access_qa(test text primary key, result integer, expected integer);

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('92000000-0000-4000-8000-000000000001','authenticated','authenticated','subscription-access-qa@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);

insert into public.organizations(id,legal_name,display_name,country_code,default_currency,timezone,status)
values ('93000000-0000-4000-8000-000000000001','Subscription Access QA','Subscription Access QA','EG','EGP','Africa/Cairo','active');

insert into public.subscriptions(organization_id,plan_id,status,trial_started_at,trial_ends_at)
select '93000000-0000-4000-8000-000000000001',id,'trialing',now()-interval '13 days',now()+interval '1 day'
from public.subscription_plans where code='trial' and active;

insert into public.organization_members(organization_id,user_id,role,status)
values ('93000000-0000-4000-8000-000000000001','92000000-0000-4000-8000-000000000001','viewer','active');

select set_config('request.jwt.claim.sub','92000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}',true);

insert into subscription_access_qa
select 'valid_trial_allows_access',case when private.has_active_financial_access('93000000-0000-4000-8000-000000000001') then 1 else 0 end,1;

update public.subscriptions
set trial_started_at=now()-interval '15 days',trial_ends_at=now()-interval '1 day'
where organization_id='93000000-0000-4000-8000-000000000001';

insert into subscription_access_qa
select 'expired_trial_denies_access',case when private.has_active_financial_access('93000000-0000-4000-8000-000000000001') then 1 else 0 end,0;

update public.subscriptions
set status='active',current_period_start=now()-interval '1 day',current_period_end=now()+interval '1 day'
where organization_id='93000000-0000-4000-8000-000000000001';

insert into subscription_access_qa
select 'active_paid_period_allows_access',case when private.has_active_financial_access('93000000-0000-4000-8000-000000000001') then 1 else 0 end,1;

update public.subscriptions set current_period_end=now()-interval '1 second'
where organization_id='93000000-0000-4000-8000-000000000001';

insert into subscription_access_qa
select 'expired_paid_period_denies_access',case when private.has_active_financial_access('93000000-0000-4000-8000-000000000001') then 1 else 0 end,0;

update public.subscriptions
set status='past_due',current_period_end=now()-interval '6 days'
where organization_id='93000000-0000-4000-8000-000000000001';

insert into subscription_access_qa
select 'past_due_within_seven_day_grace_allows_access',case when private.has_active_financial_access('93000000-0000-4000-8000-000000000001') then 1 else 0 end,1;

update public.subscriptions set current_period_end=now()-interval '8 days'
where organization_id='93000000-0000-4000-8000-000000000001';

insert into subscription_access_qa
select 'past_due_after_grace_denies_access',case when private.has_active_financial_access('93000000-0000-4000-8000-000000000001') then 1 else 0 end,0;

update public.subscriptions
set status='cancelled',current_period_end=now()+interval '30 days'
where organization_id='93000000-0000-4000-8000-000000000001';

insert into subscription_access_qa
select 'cancelled_subscription_denies_access',case when private.has_active_financial_access('93000000-0000-4000-8000-000000000001') then 1 else 0 end,0;

update public.subscriptions
set status='active',current_period_end=now()+interval '30 days'
where organization_id='93000000-0000-4000-8000-000000000001';
update public.organizations set status='suspended'
where id='93000000-0000-4000-8000-000000000001';

insert into subscription_access_qa
select 'inactive_organization_denies_access',case when private.has_active_financial_access('93000000-0000-4000-8000-000000000001') then 1 else 0 end,0;

do $qa$ declare failures text; begin
  select string_agg(test||'='||result::text||' expected '||expected::text,', ' order by test)
  into failures from subscription_access_qa where result<>expected;
  if failures is not null then raise exception 'Subscription access QA failed: %',failures; end if;
end $qa$;

select test,result,expected,'PASS' as status from subscription_access_qa order by test;
rollback;
