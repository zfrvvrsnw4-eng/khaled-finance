-- Run ONLY on khaled-finance-commercial-dev. Verifies active-organization context resolution.
begin;
create temp table context_qa(test text primary key,result text,expected text);
grant insert,select on context_qa to authenticated;

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('80000000-0000-4000-8000-000000000001','authenticated','authenticated','multi-org@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('80000000-0000-4000-8000-000000000002','authenticated','authenticated','single-org@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);

insert into public.organizations(id,legal_name,display_name) values
('81000000-0000-4000-8000-000000000001','Context Org A','Context A'),
('81000000-0000-4000-8000-000000000002','Context Org B','Context B'),
('81000000-0000-4000-8000-000000000003','Not A Member','Not Member');

-- Seed active plans before membership rows so the plan-limit trigger can validate fixtures.
insert into public.subscriptions(organization_id,plan_id,status,current_period_start,current_period_end,provider)
select o.id,sp.id,'active',now(),now()+interval '1 month','manual'
from public.organizations o
cross join public.subscription_plans sp
where o.id in (
  '81000000-0000-4000-8000-000000000001',
  '81000000-0000-4000-8000-000000000002'
)
and sp.code='professional_monthly';

insert into public.organization_members(organization_id,user_id,role,status) values
('81000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001','organization_owner','active'),
('81000000-0000-4000-8000-000000000002','80000000-0000-4000-8000-000000000001','accountant','active'),
('81000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000002','viewer','active');

set local role authenticated;
select set_config('request.jwt.claim.sub','80000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"80000000-0000-4000-8000-000000000001","email":"multi-org@kfinvalid.test"}',true);
select set_config('request.headers','{}',true);
insert into context_qa select 'multiple_memberships_without_header',coalesce(private.current_organization_id()::text,'NULL'),'NULL';

select set_config('request.headers','{"x-organization-id":"81000000-0000-4000-8000-000000000001"}',true);
insert into context_qa select 'valid_header_org_a',private.current_organization_id()::text,'81000000-0000-4000-8000-000000000001';
insert into context_qa select 'owner_role_mapping',public.current_user_role(),'owner';

select set_config('request.headers','{"x-organization-id":"81000000-0000-4000-8000-000000000002"}',true);
insert into context_qa select 'valid_header_org_b',private.current_organization_id()::text,'81000000-0000-4000-8000-000000000002';
insert into context_qa select 'accountant_role_mapping',public.current_user_role(),'accountant';

select set_config('request.headers','{"x-organization-id":"81000000-0000-4000-8000-000000000003"}',true);
insert into context_qa select 'unauthorized_header_rejected',coalesce(private.current_organization_id()::text,'NULL'),'NULL';

select set_config('request.jwt.claim.sub','80000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"80000000-0000-4000-8000-000000000002","email":"single-org@kfinvalid.test"}',true);
select set_config('request.headers','{}',true);
insert into context_qa select 'single_membership_fallback',private.current_organization_id()::text,'81000000-0000-4000-8000-000000000001';

insert into context_qa select 'viewer_role_mapping',coalesce(nullif(public.current_user_role(),''),'EMPTY'),'EMPTY';

reset role;
do $qa$ declare failures text; begin
  select string_agg(test||'='||result||' expected '||expected,', ' order by test)
  into failures from context_qa where result<>expected;
  if failures is not null then raise exception 'Organization context QA failed: %',failures; end if;
end $qa$;
select test,result,expected,'PASS' status from context_qa order by test;
rollback;
