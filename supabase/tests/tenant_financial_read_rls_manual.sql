-- Run ONLY against khaled-finance-commercial-dev. All fixture rows roll back.
begin;
create temp table tenant_read_qa(test text primary key,observed integer,expected integer);
grant insert,select on tenant_read_qa to authenticated,service_role;
insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('53000000-0000-4000-8000-000000000001','authenticated','authenticated','read-a@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('53000000-0000-4000-8000-000000000002','authenticated','authenticated','read-b@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);
insert into public.organizations(id,legal_name,display_name) values
('63000000-0000-4000-8000-000000000021','Read Org A','Read A'),
('63000000-0000-4000-8000-000000000022','Read Org B','Read B');
insert into public.subscriptions(organization_id,plan_id,status,trial_started_at,trial_ends_at)
select o.id,sp.id,'trialing',now(),now()+interval '14 days'
from public.organizations o cross join public.subscription_plans sp
where o.id in ('63000000-0000-4000-8000-000000000021','63000000-0000-4000-8000-000000000022')
and sp.code='trial';
insert into public.organization_members(organization_id,user_id,role,status) values
('63000000-0000-4000-8000-000000000021','53000000-0000-4000-8000-000000000001','organization_owner','active'),
('63000000-0000-4000-8000-000000000022','53000000-0000-4000-8000-000000000002','organization_owner','active');
set local role service_role;
select set_config('request.jwt.claim.sub','53000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"53000000-0000-4000-8000-000000000001","email":"read-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"63000000-0000-4000-8000-000000000021"}',true);
insert into public.projects(id,project_name) values('64000000-0000-4000-8000-000000000021','Read Project A');
select set_config('request.jwt.claim.sub','53000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"53000000-0000-4000-8000-000000000002","email":"read-b@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"63000000-0000-4000-8000-000000000022"}',true);
insert into public.projects(id,project_name) values('64000000-0000-4000-8000-000000000022','Read Project B');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','53000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"53000000-0000-4000-8000-000000000001","email":"read-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"63000000-0000-4000-8000-000000000021"}',true);
insert into tenant_read_qa select 'member_reads_own_org',count(*)::int,1 from public.projects;
select set_config('request.headers','{"x-organization-id":"63000000-0000-4000-8000-000000000022"}',true);
insert into tenant_read_qa select 'nonmember_cannot_switch_into_other_org',count(*)::int,0 from public.projects;
select set_config('request.jwt.claim.sub','53000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"53000000-0000-4000-8000-000000000002","email":"read-b@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"63000000-0000-4000-8000-000000000022"}',true);
insert into tenant_read_qa select 'second_member_reads_second_org',count(*)::int,1 from public.projects;
reset role;
do $$ declare failed text; begin
 select string_agg(test||'='||observed::text||' expected '||expected::text,', ') into failed from tenant_read_qa where observed<>expected;
 if failed is not null then raise exception 'Tenant read RLS QA failed: %',failed; end if;
end $$;
select test,observed,expected,'PASS' status from tenant_read_qa order by test;
rollback;
