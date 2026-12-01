-- Run ONLY against khaled-finance-commercial-dev.
-- Verifies trial (2-seat) and paid (3-seat) membership caps.
-- All users, organizations, subscriptions, and memberships are rolled back.
begin;

create temp table subscription_limit_qa(test text primary key, result integer, expected integer);
grant insert,select on subscription_limit_qa to authenticated;

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('90000000-0000-4000-8000-000000000001','authenticated','authenticated','limit-trial-owner@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('90000000-0000-4000-8000-000000000002','authenticated','authenticated','limit-trial-user@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('90000000-0000-4000-8000-000000000003','authenticated','authenticated','limit-trial-extra@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('90000000-0000-4000-8000-000000000004','authenticated','authenticated','limit-paid-owner@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('90000000-0000-4000-8000-000000000005','authenticated','authenticated','limit-paid-accountant@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('90000000-0000-4000-8000-000000000006','authenticated','authenticated','limit-paid-operator@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('90000000-0000-4000-8000-000000000007','authenticated','authenticated','limit-paid-extra@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);

insert into public.organizations(id,legal_name,display_name) values
('91000000-0000-4000-8000-000000000001','Trial Limit QA','Trial Limit QA'),
('91000000-0000-4000-8000-000000000002','Paid Limit QA','Paid Limit QA');

insert into public.subscriptions(organization_id,plan_id,status,trial_started_at,trial_ends_at)
select '91000000-0000-4000-8000-000000000001',id,'trialing',now(),now()+interval '14 days'
from public.subscription_plans where code='trial';

insert into public.subscriptions(organization_id,plan_id,status,current_period_start,current_period_end,provider)
select '91000000-0000-4000-8000-000000000002',id,'active',now(),now()+interval '1 month','manual'
from public.subscription_plans where code='professional_monthly';

insert into public.organization_members(organization_id,user_id,role,status) values
('91000000-0000-4000-8000-000000000001','90000000-0000-4000-8000-000000000001','organization_owner','active'),
('91000000-0000-4000-8000-000000000001','90000000-0000-4000-8000-000000000002','viewer','active'),
('91000000-0000-4000-8000-000000000002','90000000-0000-4000-8000-000000000004','organization_owner','active'),
('91000000-0000-4000-8000-000000000002','90000000-0000-4000-8000-000000000005','accountant','active'),
('91000000-0000-4000-8000-000000000002','90000000-0000-4000-8000-000000000006','operator','active');

do $qa$ begin
  begin
    insert into public.organization_members(organization_id,user_id,role,status)
    values ('91000000-0000-4000-8000-000000000001','90000000-0000-4000-8000-000000000003','viewer','active');
    insert into subscription_limit_qa values ('trial_rejects_third_member',0,1);
  exception when check_violation then
    insert into subscription_limit_qa values ('trial_rejects_third_member',1,1);
  end;
  begin
    insert into public.organization_members(organization_id,user_id,role,status)
    values ('91000000-0000-4000-8000-000000000002','90000000-0000-4000-8000-000000000007','viewer','active');
    insert into subscription_limit_qa values ('professional_rejects_fourth_member',0,1);
  exception when check_violation then
    insert into subscription_limit_qa values ('professional_rejects_fourth_member',1,1);
  end;
end $qa$;

insert into subscription_limit_qa
select 'trial_keeps_two_active_members',count(*)::int,2
from public.organization_members
where organization_id='91000000-0000-4000-8000-000000000001' and status='active';

insert into subscription_limit_qa
select 'professional_keeps_three_active_members',count(*)::int,3
from public.organization_members
where organization_id='91000000-0000-4000-8000-000000000002' and status='active';

do $qa$ declare failures text; begin
  select string_agg(test||'='||result::text||' expected '||expected::text,', ' order by test)
  into failures from subscription_limit_qa where result<>expected;
  if failures is not null then raise exception 'Subscription member limit QA failed: %',failures; end if;
end $qa$;

select test,result,expected,'PASS' as status from subscription_limit_qa order by test;
rollback;
