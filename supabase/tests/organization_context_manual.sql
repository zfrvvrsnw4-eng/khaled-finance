-- Run ONLY against khaled-finance-commercial-dev. All fixtures roll back.
begin;
create temp table org_context_qa(test text primary key, passed boolean not null);
grant insert,select on org_context_qa to authenticated;
insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('51000000-0000-4000-8000-000000000001','authenticated','authenticated','org-context@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);
insert into public.organizations(id,legal_name,display_name) values
('61000000-0000-4000-8000-000000000011','Context Org A','Context A'),
('61000000-0000-4000-8000-000000000012','Context Org B','Context B');
insert into public.subscriptions(organization_id,plan_id,status,current_period_start,current_period_end,provider)
select o.id,sp.id,'active',now(),now()+interval '1 month','manual'
from public.organizations o cross join public.subscription_plans sp
where o.id in ('61000000-0000-4000-8000-000000000011','61000000-0000-4000-8000-000000000012')
and sp.code='professional_monthly';
insert into public.organization_members(organization_id,user_id,role,status) values
('61000000-0000-4000-8000-000000000011','51000000-0000-4000-8000-000000000001','organization_owner','active'),
('61000000-0000-4000-8000-000000000012','51000000-0000-4000-8000-000000000001','accountant','active');
set local role authenticated;
select set_config('request.jwt.claim.sub','51000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"51000000-0000-4000-8000-000000000001","email":"org-context@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"61000000-0000-4000-8000-000000000011"}',true);
insert into org_context_qa values('owner_role_in_selected_org',public.current_user_role()='owner');
select set_config('request.headers','{"x-organization-id":"61000000-0000-4000-8000-000000000012"}',true);
insert into org_context_qa values('accountant_role_in_selected_org',public.current_user_role()='accountant');
select set_config('request.headers','{"x-organization-id":"61000000-0000-4000-8000-000000000099"}',true);
insert into org_context_qa values('non_member_org_context_rejected',private.current_organization_id() is null and public.current_user_role()='');
select set_config('request.headers','{}',true);
insert into org_context_qa values('ambiguous_multi_org_context_rejected',private.current_organization_id() is null);
reset role;
do $$ declare failed text; begin
 select string_agg(test,', ') into failed from org_context_qa where not passed;
 if failed is not null then raise exception 'Organization context QA failed: %',failed; end if;
end $$;
select test,passed,'PASS' status from org_context_qa order by test;
rollback;
