-- Run ONLY against khaled-finance-commercial-dev. All fixture rows roll back.
begin;
create temp table org_propagation_qa(test text primary key,passed boolean not null);
grant insert,select on org_propagation_qa to service_role;
insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('52000000-0000-4000-8000-000000000001','authenticated','authenticated','prop-owner@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('52000000-0000-4000-8000-000000000002','authenticated','authenticated','prop-outsider@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);
insert into public.organizations(id,legal_name,display_name) values
('62000000-0000-4000-8000-000000000011','Propagation Org A','Propagation A'),
('62000000-0000-4000-8000-000000000012','Propagation Org B','Propagation B');
insert into public.subscriptions(organization_id,plan_id,status,current_period_start,current_period_end,provider)
select o.id,sp.id,'active',now(),now()+interval '1 month','manual'
from public.organizations o cross join public.subscription_plans sp
where o.id in ('62000000-0000-4000-8000-000000000011','62000000-0000-4000-8000-000000000012')
and sp.code='professional_monthly';
insert into public.organization_members(organization_id,user_id,role,status) values
('62000000-0000-4000-8000-000000000011','52000000-0000-4000-8000-000000000001','organization_owner','active');
set local role service_role;
select set_config('request.jwt.claim.sub','52000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"52000000-0000-4000-8000-000000000001","email":"prop-owner@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"62000000-0000-4000-8000-000000000011"}',true);

insert into public.projects(id,project_name,organization_id)
values('63000000-0000-4000-8000-000000000011','Scoped Project',null);
insert into public.people(id,full_name,organization_id)
values('64000000-0000-4000-8000-000000000011','Scoped Person',null);
insert into public.accounts(id,account_name,account_type,project_id,owner_person_id)
values('65000000-0000-4000-8000-000000000011','Scoped Investor','investor_funds','63000000-0000-4000-8000-000000000011','64000000-0000-4000-8000-000000000011');
insert into public.accounts(id,account_name,account_type,project_id)
values('65000000-0000-4000-8000-000000000012','Scoped Project Funds','project_funds','63000000-0000-4000-8000-000000000011');
insert into public.transactions(id,transaction_type,amount,project_id,person_id,from_account_id,to_account_id)
values('66000000-0000-4000-8000-000000000011','investment',500,'63000000-0000-4000-8000-000000000011','64000000-0000-4000-8000-000000000011','65000000-0000-4000-8000-000000000011','65000000-0000-4000-8000-000000000012');
insert into public.journal_entries(id,description,transaction_id)
values('67000000-0000-4000-8000-000000000011','Scoped journal','66000000-0000-4000-8000-000000000011');
insert into public.journal_lines(journal_entry_id,account_id,debit,credit)
values('67000000-0000-4000-8000-000000000011','65000000-0000-4000-8000-000000000012',500,0);

insert into org_propagation_qa
select 'organization_scope_propagated_to_child_records',
 count(*)=6 from (
  select organization_id from public.projects where id='63000000-0000-4000-8000-000000000011' and organization_id='62000000-0000-4000-8000-000000000011'
  union all select organization_id from public.people where id='64000000-0000-4000-8000-000000000011' and organization_id='62000000-0000-4000-8000-000000000011'
  union all select organization_id from public.accounts where id in ('65000000-0000-4000-8000-000000000011','65000000-0000-4000-8000-000000000012') and organization_id='62000000-0000-4000-8000-000000000011'
  union all select organization_id from public.transactions where id='66000000-0000-4000-8000-000000000011' and organization_id='62000000-0000-4000-8000-000000000011'
  union all select organization_id from public.journal_entries where id='67000000-0000-4000-8000-000000000011' and organization_id='62000000-0000-4000-8000-000000000011'
 ) scoped;

do $$ begin
  begin
    insert into public.agreements(id,project_id,person_id,capital_amount,organization_id)
    values('68000000-0000-4000-8000-000000000011','63000000-0000-4000-8000-000000000011','64000000-0000-4000-8000-000000000011',100,'62000000-0000-4000-8000-000000000012');
    insert into org_propagation_qa values('wrong_explicit_org_rejected',false);
  exception when insufficient_privilege or check_violation then
    insert into org_propagation_qa values('wrong_explicit_org_rejected',true);
  end;
end $$;

select set_config('request.headers','{"x-organization-id":"62000000-0000-4000-8000-000000000012"}',true);
do $$ begin
  begin
    insert into public.projects(id,project_name)
    values('63000000-0000-4000-8000-000000000012','Unauthorized Project');
    insert into org_propagation_qa values('nonmember_cannot_create_root_record',false);
  exception when insufficient_privilege then
    insert into org_propagation_qa values('nonmember_cannot_create_root_record',true);
  end;
end $$;

reset role;
do $$ declare failed text; begin
 select string_agg(test,', ') into failed from org_propagation_qa where not passed;
 if failed is not null then raise exception 'Organization propagation QA failed: %',failed; end if;
end $$;
select test,passed,'PASS' status from org_propagation_qa order by test;
rollback;
