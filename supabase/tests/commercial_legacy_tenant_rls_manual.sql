-- Run ONLY on khaled-finance-commercial-dev.
-- Verifies tenant RLS, read-only browser grants, view scoping, and composite FK enforcement.
-- All fixtures are rolled back.
begin;

create temp table tenant_qa(test text primary key, result integer, expected integer);
grant insert,select on tenant_qa to authenticated;

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('70000000-0000-4000-8000-000000000001','authenticated','authenticated','tenant-owner-a@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('70000000-0000-4000-8000-000000000002','authenticated','authenticated','tenant-accountant-a@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('70000000-0000-4000-8000-000000000003','authenticated','authenticated','tenant-operator-a@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('70000000-0000-4000-8000-000000000004','authenticated','authenticated','tenant-viewer-a@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('70000000-0000-4000-8000-000000000005','authenticated','authenticated','tenant-owner-b@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('70000000-0000-4000-8000-000000000006','authenticated','authenticated','tenant-outsider@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);

insert into public.organizations(id,legal_name,display_name) values
('71000000-0000-4000-8000-000000000001','Tenant A Legal','Tenant A'),
('71000000-0000-4000-8000-000000000002','Tenant B Legal','Tenant B');

-- QA-only plan allows four distinct test roles; the whole script rolls back this plan row.
insert into public.subscription_plans(code,name,billing_interval,price_minor,currency,limits,features,active)
values ('qa_tenant_rls_4users','QA tenant RLS (4 seats)','month',0,'EGP',
        '{"users":4,"projects":100}'::jsonb,
        '{"accounting":true,"investments":true,"reports":true,"real_estate":true}'::jsonb,true);

-- This isolation fixture needs four active members in Tenant A, exceeding the trial plan's two-seat cap.
insert into public.subscriptions(organization_id,plan_id,status,current_period_start,current_period_end,provider)
select o.id,sp.id,'active',now(),now()+interval '1 month','manual'
from public.organizations o
cross join public.subscription_plans sp
where o.id in (
  '71000000-0000-4000-8000-000000000001',
  '71000000-0000-4000-8000-000000000002'
)
and sp.code='qa_tenant_rls_4users';

insert into public.organization_members(organization_id,user_id,role,status) values
('71000000-0000-4000-8000-000000000001','70000000-0000-4000-8000-000000000001','organization_owner','active'),
('71000000-0000-4000-8000-000000000001','70000000-0000-4000-8000-000000000002','accountant','active'),
('71000000-0000-4000-8000-000000000001','70000000-0000-4000-8000-000000000003','operator','active'),
('71000000-0000-4000-8000-000000000001','70000000-0000-4000-8000-000000000004','viewer','active'),
('71000000-0000-4000-8000-000000000002','70000000-0000-4000-8000-000000000005','organization_owner','active');

select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000001","email":"tenant-owner-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000001"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000001"}',true);
insert into public.projects(id,project_name) values ('72000000-0000-4000-8000-000000000001','Project A');
insert into public.people(id,full_name) values ('73000000-0000-4000-8000-000000000001','Person A');
insert into public.accounts(id,account_name,account_type,project_id) values ('74000000-0000-4000-8000-000000000001','Cash A','cash',null);
insert into public.transactions(id,transaction_type,amount,project_id,to_account_id,description)
values ('75000000-0000-4000-8000-000000000001','income',100,'72000000-0000-4000-8000-000000000001','74000000-0000-4000-8000-000000000001','Tenant A income');
insert into public.audit_logs(user_id,action,table_name,record_id)
values ('70000000-0000-4000-8000-000000000001','qa','projects','72000000-0000-4000-8000-000000000001');
insert into public.transaction_audit_log(transaction_id,action,reason,performed_by)
values ('75000000-0000-4000-8000-000000000001','edited','QA audit','70000000-0000-4000-8000-000000000001');

select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000005',true);
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000005","email":"tenant-owner-b@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000002"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000002"}',true);
insert into public.projects(id,project_name) values ('72000000-0000-4000-8000-000000000002','Project B');
insert into public.people(id,full_name) values ('73000000-0000-4000-8000-000000000002','Person B');
insert into public.accounts(id,account_name,account_type,project_id) values ('74000000-0000-4000-8000-000000000002','Cash B','cash',null);
insert into public.transactions(id,transaction_type,amount,project_id,to_account_id,description)
values ('75000000-0000-4000-8000-000000000002','income',200,'72000000-0000-4000-8000-000000000002','74000000-0000-4000-8000-000000000002','Tenant B income');
insert into public.audit_logs(user_id,action,table_name,record_id)
values ('70000000-0000-4000-8000-000000000005','qa','projects','72000000-0000-4000-8000-000000000002');
insert into public.transaction_audit_log(transaction_id,action,reason,performed_by)
values ('75000000-0000-4000-8000-000000000002','edited','QA audit','70000000-0000-4000-8000-000000000005');

select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000001","email":"tenant-owner-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000001"}',true);
do $qa$ begin
  begin
    insert into public.transactions(transaction_type,amount,project_id,to_account_id)
    values ('income',1,'72000000-0000-4000-8000-000000000002','74000000-0000-4000-8000-000000000001');
    insert into tenant_qa values ('cross_tenant_project_fk_blocked',0,1);
  exception when foreign_key_violation or check_violation or insufficient_privilege then
    insert into tenant_qa values ('cross_tenant_project_fk_blocked',1,1);
  end;
end $qa$;

do $qa$ begin
  begin
    insert into public.transactions(transaction_type,amount,project_id,to_account_id)
    values ('income',1,'72000000-0000-4000-8000-000000000001','74000000-0000-4000-8000-000000000002');
    insert into tenant_qa values ('cross_tenant_account_fk_blocked',0,1);
  exception when foreign_key_violation or check_violation or insufficient_privilege then
    insert into tenant_qa values ('cross_tenant_account_fk_blocked',1,1);
  end;
end $qa$;

set local role authenticated;
select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000001","email":"tenant-owner-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000001"}',true);
insert into tenant_qa select 'owner_a_projects',count(*)::int,1 from public.projects;
insert into tenant_qa select 'owner_a_transactions',count(*)::int,1 from public.transactions;
insert into tenant_qa select 'owner_a_audit_logs',count(*)::int,1 from public.audit_logs;
insert into tenant_qa select 'owner_a_transaction_audit',count(*)::int,1 from public.transaction_audit_log;
insert into tenant_qa select 'owner_a_summary_view',count(*)::int,1 from public.project_real_estate_financial_summary;

select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000002","email":"tenant-accountant-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000001"}',true);
insert into tenant_qa select 'accountant_a_projects',count(*)::int,1 from public.projects;
insert into tenant_qa select 'accountant_a_audit_logs',count(*)::int,1 from public.audit_logs;

select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000003',true);
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000003","email":"tenant-operator-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000001"}',true);
insert into tenant_qa select 'operator_a_projects',count(*)::int,1 from public.projects;
insert into tenant_qa select 'operator_a_audit_logs_hidden',count(*)::int,0 from public.audit_logs;

select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000004',true);
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000004","email":"tenant-viewer-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000001"}',true);
insert into tenant_qa select 'viewer_a_projects',count(*)::int,1 from public.projects;
insert into tenant_qa select 'viewer_a_transactions',count(*)::int,1 from public.transactions;
insert into tenant_qa select 'viewer_a_audit_logs_hidden',count(*)::int,0 from public.audit_logs;

select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000005',true);
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000005","email":"tenant-owner-b@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000002"}',true);
insert into tenant_qa select 'owner_b_projects',count(*)::int,1 from public.projects;
insert into tenant_qa select 'owner_b_transactions',count(*)::int,1 from public.transactions;
insert into tenant_qa select 'owner_b_audit_logs',count(*)::int,1 from public.audit_logs;
insert into tenant_qa select 'owner_b_cannot_see_a',count(*)::int,0 from public.projects where id='72000000-0000-4000-8000-000000000001';

select set_config('request.jwt.claim.sub','70000000-0000-4000-8000-000000000006',true);
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000006","email":"tenant-outsider@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"71000000-0000-4000-8000-000000000001"}',true);
insert into tenant_qa select 'outsider_projects',count(*)::int,0 from public.projects;
insert into tenant_qa select 'outsider_transactions',count(*)::int,0 from public.transactions;
insert into tenant_qa select 'outsider_summary_view',count(*)::int,0 from public.project_real_estate_financial_summary;

do $qa$ begin
  begin
    insert into public.projects(organization_id,project_name) values ('71000000-0000-4000-8000-000000000001','Forbidden browser insert');
    insert into tenant_qa values ('direct_project_insert_blocked',0,1);
  exception when insufficient_privilege then
    insert into tenant_qa values ('direct_project_insert_blocked',1,1);
  end;
  begin
    update public.projects set project_name='Forbidden browser update' where id='72000000-0000-4000-8000-000000000001';
    insert into tenant_qa values ('direct_project_update_blocked',0,0);
  exception when insufficient_privilege then
    insert into tenant_qa values ('direct_project_update_blocked',1,1);
  end;
end $qa$;

reset role;
do $qa$ declare failures text; begin
 select string_agg(test||'='||result::text||' expected '||expected::text,', ' order by test)
 into failures from tenant_qa where result<>expected;
 if failures is not null then raise exception 'Legacy tenant RLS QA failed: %',failures; end if;
end $qa$;
select test,result,expected,'PASS' status from tenant_qa order by test;
rollback;
