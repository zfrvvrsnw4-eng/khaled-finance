-- Tenant read-isolation regression test. Run ONLY on isolated development project.
-- Fixtures are rolled back at the end.
begin;
create temp table qa_tenant_results(test text primary key,result integer);
grant insert,select on qa_tenant_results to authenticated;
insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('31000000-0000-4000-8000-000000000001','authenticated','authenticated','qa-tenant-a@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('31000000-0000-4000-8000-000000000002','authenticated','authenticated','qa-tenant-b@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('31000000-0000-4000-8000-000000000003','authenticated','authenticated','qa-tenant-outsider@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('31000000-0000-4000-8000-000000000004','authenticated','authenticated','qa-tenant-support@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('31000000-0000-4000-8000-000000000005','authenticated','authenticated','qa-tenant-viewer@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);
insert into public.organizations(id,legal_name,display_name) values
('41000000-0000-4000-8000-000000000001','QA Tenant A','QA Tenant A'),
('41000000-0000-4000-8000-000000000002','QA Tenant B','QA Tenant B');
insert into public.organization_members(organization_id,user_id,role,status) values
('41000000-0000-4000-8000-000000000001','31000000-0000-4000-8000-000000000001','organization_owner','active'),
('41000000-0000-4000-8000-000000000002','31000000-0000-4000-8000-000000000002','accountant','active'),
('41000000-0000-4000-8000-000000000002','31000000-0000-4000-8000-000000000005','viewer','active');
insert into public.platform_admins(user_id,role) values ('31000000-0000-4000-8000-000000000004','support');
select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000001',true);
insert into public.projects(id,project_name,organization_id) values
('51000000-0000-4000-8000-000000000001','Tenant A private project','41000000-0000-4000-8000-000000000001');
select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000002',true);
insert into public.projects(id,project_name,organization_id) values
('51000000-0000-4000-8000-000000000002','Tenant B private project','41000000-0000-4000-8000-000000000002');
set local role authenticated;
select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000001',true);
insert into qa_tenant_results select 'owner_reads_own_org_only',count(*)::int from public.projects;
do $$ begin
  begin
    update public.projects set project_name='forbidden' where id='51000000-0000-4000-8000-000000000001';
    insert into qa_tenant_results values ('owner_update_blocked',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('owner_update_blocked',1);
  end;
end $$;
select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000005',true);
insert into qa_tenant_results select 'viewer_reads_own_org_only',count(*)::int from public.projects;
select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000003',true);
insert into qa_tenant_results select 'outsider_reads_none',count(*)::int from public.projects;
select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000004',true);
insert into qa_tenant_results select 'platform_support_reads_no_finance',count(*)::int from public.projects;
reset role;
do $$
declare failures text;
begin
 select string_agg(test||'='||result::text,', ' order by test) into failures
 from qa_tenant_results
 where result <> case test
   when 'owner_reads_own_org_only' then 1
   when 'owner_update_blocked' then 1
   when 'viewer_reads_own_org_only' then 1
   when 'outsider_reads_none' then 0
   when 'platform_support_reads_no_finance' then 0
   else -1 end;
 if failures is not null then raise exception 'Tenant read isolation failed: %',failures; end if;
end $$;
select test,result,'PASS' status from qa_tenant_results order by test;
rollback;
