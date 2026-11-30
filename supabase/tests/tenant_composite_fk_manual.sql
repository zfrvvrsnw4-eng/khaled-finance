-- Run ONLY against khaled-finance-commercial-dev. All fixture rows roll back.
begin;
create temp table tenant_fk_qa(test text primary key, passed boolean not null);

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('60000000-0000-4000-8000-000000000001','authenticated','authenticated','fk-owner-a@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('60000000-0000-4000-8000-000000000002','authenticated','authenticated','fk-owner-b@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);

insert into public.organizations(id,legal_name,display_name) values
('61000000-0000-4000-8000-000000000001','Tenant A QA','Tenant A'),
('61000000-0000-4000-8000-000000000002','Tenant B QA','Tenant B');

insert into public.subscriptions(organization_id,plan_id,status,current_period_start,current_period_end,provider)
select o.id,sp.id,'active',now(),now()+interval '1 month','manual'
from public.organizations o cross join public.subscription_plans sp
where o.id in ('61000000-0000-4000-8000-000000000001','61000000-0000-4000-8000-000000000002')
and sp.code='professional_monthly';

insert into public.organization_members(organization_id,user_id,role,status) values
('61000000-0000-4000-8000-000000000001','60000000-0000-4000-8000-000000000001','organization_owner','active'),
('61000000-0000-4000-8000-000000000002','60000000-0000-4000-8000-000000000002','organization_owner','active');

select set_config('request.jwt.claim.sub','60000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","email":"fk-owner-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"61000000-0000-4000-8000-000000000001"}',true);
insert into public.projects(id,project_name) values ('62000000-0000-4000-8000-000000000001','Project A');
insert into public.people(id,full_name) values ('63000000-0000-4000-8000-000000000001','Person A');
insert into public.accounts(id,account_name,account_type,owner_person_id)
values('63500000-0000-4000-8000-000000000001','Account A','cash','63000000-0000-4000-8000-000000000001');
insert into public.transactions(id,transaction_type,amount,project_id,person_id,from_account_id)
values('63700000-0000-4000-8000-000000000001','investment',1000,'62000000-0000-4000-8000-000000000001','63000000-0000-4000-8000-000000000001','63500000-0000-4000-8000-000000000001');

select set_config('request.jwt.claim.sub','60000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000002","email":"fk-owner-b@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"61000000-0000-4000-8000-000000000002"}',true);
insert into public.projects(id,project_name) values ('62000000-0000-4000-8000-000000000002','Project B');
insert into public.people(id,full_name) values ('63000000-0000-4000-8000-000000000002','Person B');

select set_config('request.jwt.claim.sub','60000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","email":"fk-owner-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"61000000-0000-4000-8000-000000000001"}',true);

do $qa$ begin
  begin
    insert into public.agreements(id,project_id,person_id,capital_amount)
    values('64000000-0000-4000-8000-000000000001','62000000-0000-4000-8000-000000000001','63000000-0000-4000-8000-000000000002',1000);
    insert into tenant_fk_qa values('agreement_cross_tenant_person_rejected',false);
  exception when foreign_key_violation or check_violation or insufficient_privilege then
    insert into tenant_fk_qa values('agreement_cross_tenant_person_rejected',true);
  end;
  begin
    insert into public.accounts(id,account_name,account_type,owner_person_id)
    values('63500000-0000-4000-8000-000000000002','Invalid Account','cash','63000000-0000-4000-8000-000000000002');
    insert into tenant_fk_qa values('account_cross_tenant_owner_rejected',false);
  exception when foreign_key_violation or check_violation or insufficient_privilege then
    insert into tenant_fk_qa values('account_cross_tenant_owner_rejected',true);
  end;
  begin
    insert into public.journal_entries(id,description,transaction_id,organization_id)
    values('64500000-0000-4000-8000-000000000001','Invalid journal link','63700000-0000-4000-8000-000000000001','61000000-0000-4000-8000-000000000002');
    insert into tenant_fk_qa values('journal_cross_tenant_transaction_rejected',false);
  exception when foreign_key_violation or check_violation or insufficient_privilege then
    insert into tenant_fk_qa values('journal_cross_tenant_transaction_rejected',true);
  end;
end $qa$;

insert into tenant_fk_qa
select 'all_59_composite_constraints_present',count(*)=59
from pg_constraint
where contype='f' and conname like 'tenant\_%' escape '\';

do $qa$ declare failed text; begin
  select string_agg(test,', ') into failed from tenant_fk_qa where not passed;
  if failed is not null then raise exception 'Tenant FK tests failed: %',failed; end if;
end $qa$;
select test,passed,'PASS' status from tenant_fk_qa order by test;
rollback;
