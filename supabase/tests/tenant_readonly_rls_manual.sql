-- Tenant isolation and scoped-write regression test. Run ONLY on isolated development project.
-- All users, organizations, projects, and settlements are rolled back.
begin;
create temp table qa_tenant_results(test text primary key,result integer);
grant insert,select on qa_tenant_results to authenticated;

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('31000000-0000-4000-8000-000000000001','authenticated','authenticated','qa-tenant-a@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('31000000-0000-4000-8000-000000000002','authenticated','authenticated','qa-tenant-b-operator@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('31000000-0000-4000-8000-000000000003','authenticated','authenticated','qa-tenant-outsider@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('31000000-0000-4000-8000-000000000004','authenticated','authenticated','qa-tenant-support@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('31000000-0000-4000-8000-000000000005','authenticated','authenticated','qa-tenant-viewer@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('31000000-0000-4000-8000-000000000006','authenticated','authenticated','qa-tenant-b-accountant@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);

insert into public.organizations(id,legal_name,display_name) values
('41000000-0000-4000-8000-000000000001','QA Tenant A','QA Tenant A'),
('41000000-0000-4000-8000-000000000002','QA Tenant B','QA Tenant B');
insert into public.subscriptions(organization_id,plan_id,status,current_period_start,current_period_end,provider)
select o.id,sp.id,'active',now(),now()+interval '1 month','manual'
from public.organizations o cross join public.subscription_plans sp
where o.id in ('41000000-0000-4000-8000-000000000001','41000000-0000-4000-8000-000000000002')
and sp.code='professional_monthly';
insert into public.organization_members(organization_id,user_id,role,status) values
('41000000-0000-4000-8000-000000000001','31000000-0000-4000-8000-000000000001','organization_owner','active'),
('41000000-0000-4000-8000-000000000002','31000000-0000-4000-8000-000000000002','operator','active'),
('41000000-0000-4000-8000-000000000002','31000000-0000-4000-8000-000000000005','viewer','active'),
('41000000-0000-4000-8000-000000000002','31000000-0000-4000-8000-000000000006','accountant','active');
insert into public.platform_admins(user_id,role) values ('31000000-0000-4000-8000-000000000004','support');

insert into qa_tenant_results
select 'scoped_write_rpc_configuration',count(*)::int
from pg_proc priv
join pg_namespace pn on pn.oid=priv.pronamespace and pn.nspname='private'
join pg_proc pub on pub.proname=priv.proname and pub.proargtypes=priv.proargtypes
join pg_namespace qn on qn.oid=pub.pronamespace and qn.nspname='public'
where priv.proname in ('create_unit_installment_schedule','record_project_cost','record_unit_sale_receipt')
  and priv.prosecdef and not pub.prosecdef
  and has_function_privilege('authenticated',priv.oid,'EXECUTE')
  and has_function_privilege('authenticated',pub.oid,'EXECUTE')
  and not has_function_privilege('anon',priv.oid,'EXECUTE')
  and not has_function_privilege('anon',pub.oid,'EXECUTE');
insert into qa_tenant_results
select 'internal_rpc_not_exposed',count(*)::int
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname in ('reverse_transaction_journal','prepare_project_settlement')
  and not has_function_privilege('authenticated',p.oid,'EXECUTE')
  and not has_function_privilege('anon',p.oid,'EXECUTE');

set local role authenticated;
select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000001',true);
select set_config('request.headers','{"x-organization-id":"41000000-0000-4000-8000-000000000001"}',true);
insert into public.projects(id,project_name,description,project_type)
values('51000000-0000-4000-8000-000000000001','Tenant A private project','created through tenant-scoped RLS','real_estate');
insert into public.people(id,full_name)
values('61000000-0000-4000-8000-000000000001','QA Person A');
insert into public.project_settlements(id,project_id,period_start,period_end)
values('71000000-0000-4000-8000-000000000001','51000000-0000-4000-8000-000000000001','2026-01-01','2026-01-31');
insert into qa_tenant_results select 'owner_reads_own_org_only',count(*)::int from public.projects;
do $qa$ declare affected integer := 0; begin
  begin
    update public.projects set description='owner update allowed' where id='51000000-0000-4000-8000-000000000001';
    get diagnostics affected = row_count;
  exception when insufficient_privilege then
    affected := 0;
  end;
  insert into qa_tenant_results values ('owner_direct_project_update_blocked',case when affected=0 then 0 else 1 end);
end $qa$;
insert into qa_tenant_results select 'owner_reads_own_draft_settlement',count(*)::int
from public.project_settlements where id='71000000-0000-4000-8000-000000000001';

select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000002',true);
select set_config('request.headers','{"x-organization-id":"41000000-0000-4000-8000-000000000002"}',true);
insert into public.projects(id,project_name,project_type)
values('51000000-0000-4000-8000-000000000002','Tenant B private project','real_estate');
insert into public.project_units(id,project_id,unit_code)
values('62000000-0000-4000-8000-000000000001','51000000-0000-4000-8000-000000000002','QA-B-01');
insert into public.unit_sales(id,unit_id,buyer_name,sale_price)
values('63000000-0000-4000-8000-000000000001','62000000-0000-4000-8000-000000000001','QA Buyer B',1000);
insert into qa_tenant_results select 'operator_creates_unit_and_sale',count(*)::int from public.unit_sales where id='63000000-0000-4000-8000-000000000001';
insert into qa_tenant_results
select 'sale_insert_marks_unit_sold',
       case when status='sold' then 1 else 0 end
from public.project_units where id='62000000-0000-4000-8000-000000000001';

select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000006',true);
select set_config('request.headers','{"x-organization-id":"41000000-0000-4000-8000-000000000002"}',true);
insert into public.project_units(id,project_id,unit_code)
values('62000000-0000-4000-8000-000000000002','51000000-0000-4000-8000-000000000002','QA-B-02');
do $qa$ begin
  begin
    insert into public.unit_sales(id,unit_id,buyer_name,sale_price)
    values('63000000-0000-4000-8000-000000000002','62000000-0000-4000-8000-000000000002','Accountant Buyer',1000);
    insert into qa_tenant_results values ('accountant_unit_sale_insert_blocked',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('accountant_unit_sale_insert_blocked',1);
  end;
end $qa$;

select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000001',true);
select set_config('request.headers','{"x-organization-id":"41000000-0000-4000-8000-000000000001"}',true);
do $qa$ begin
  begin
    perform public.create_unit_installment_schedule('63000000-0000-4000-8000-000000000001',3,current_date);
    insert into qa_tenant_results values ('cross_tenant_installment_rpc_blocked',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('cross_tenant_installment_rpc_blocked',1);
  end;
end $qa$;
do $qa$ begin
  begin
    perform public.record_project_cost('51000000-0000-4000-8000-000000000002','land',100,now(),'QA cross tenant',null,'81000000-0000-4000-8000-000000000001');
    insert into qa_tenant_results values ('cross_tenant_project_cost_rpc_blocked',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('cross_tenant_project_cost_rpc_blocked',1);
  end;
end $qa$;
do $qa$ begin
  begin
    perform public.record_unit_sale_receipt('63000000-0000-4000-8000-000000000001',null,100,now(),null,null,'82000000-0000-4000-8000-000000000001');
    insert into qa_tenant_results values ('cross_tenant_sale_receipt_rpc_blocked',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('cross_tenant_sale_receipt_rpc_blocked',1);
  end;
end $qa$;
do $qa$ begin
  begin
    perform public.create_account_with_opening_balance('QA forbidden account','cash','51000000-0000-4000-8000-000000000002',null,'EGP',0,null);
    insert into qa_tenant_results values ('cross_tenant_account_rpc_blocked',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('cross_tenant_account_rpc_blocked',1);
  end;
end $qa$;
do $qa$ declare affected integer := 0; begin
  begin
    update public.projects set project_name='cross-tenant attack' where id='51000000-0000-4000-8000-000000000002';
    get diagnostics affected = row_count;
  exception when insufficient_privilege then
    affected := 0;
  end;
  insert into qa_tenant_results values ('owner_cross_tenant_update',case when affected=0 then 0 else 1 end);
end $qa$;
do $$ begin
  begin
    perform private.require_financial_record_org('projects','51000000-0000-4000-8000-000000000002');
    insert into qa_tenant_results values ('owner_cross_tenant_rpc_blocked',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('owner_cross_tenant_rpc_blocked',1);
  end;
end $$;
do $$ begin
  begin
    insert into public.project_settlements(id,project_id,period_start,period_end,status)
    values('71000000-0000-4000-8000-000000000002','51000000-0000-4000-8000-000000000001','2026-02-01','2026-02-28','approved');
    insert into qa_tenant_results values ('owner_cannot_insert_approved_settlement',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('owner_cannot_insert_approved_settlement',1);
  end;
end $$;

select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000005',true);
select set_config('request.headers','{"x-organization-id":"41000000-0000-4000-8000-000000000002"}',true);
insert into qa_tenant_results select 'viewer_reads_own_org_only',count(*)::int from public.projects;
do $qa$ declare affected integer := 0; begin
  begin
    update public.projects set description='viewer forbidden' where id='51000000-0000-4000-8000-000000000002';
    get diagnostics affected = row_count;
  exception when insufficient_privilege then
    affected := 0;
  end;
  insert into qa_tenant_results values ('viewer_update_blocked',case when affected=0 then 0 else 1 end);
end $qa$;
do $$ begin
  begin
    insert into public.projects(id,project_name)
    values('51000000-0000-4000-8000-000000000003','Viewer forbidden');
    insert into qa_tenant_results values ('viewer_insert_blocked',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('viewer_insert_blocked',1);
  end;
end $$;

select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000003',true);
select set_config('request.headers','{"x-organization-id":"{}"}',true);
insert into qa_tenant_results select 'outsider_reads_none',count(*)::int from public.projects;
do $$ begin
  begin
    perform private.require_current_organization();
    insert into qa_tenant_results values ('outsider_write_context_blocked',0);
  exception when insufficient_privilege then
    insert into qa_tenant_results values ('outsider_write_context_blocked',1);
  end;
end $$;

select set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000004',true);
select set_config('request.headers','{"x-organization-id":"{}"}',true);
insert into qa_tenant_results select 'platform_support_reads_no_finance',count(*)::int from public.projects;

reset role;
do $$
declare failures text;
begin
 select string_agg(test||'='||result::text,', ' order by test) into failures
 from qa_tenant_results
 where result <> case test
   when 'scoped_write_rpc_configuration' then 3
   when 'internal_rpc_not_exposed' then 2
   when 'operator_creates_unit_and_sale' then 1
   when 'sale_insert_marks_unit_sold' then 1
   when 'accountant_unit_sale_insert_blocked' then 1
   when 'cross_tenant_installment_rpc_blocked' then 1
   when 'cross_tenant_project_cost_rpc_blocked' then 1
   when 'cross_tenant_sale_receipt_rpc_blocked' then 1
   when 'cross_tenant_account_rpc_blocked' then 1
   when 'owner_reads_own_org_only' then 1
   when 'owner_direct_project_update_blocked' then 0
   when 'owner_reads_own_draft_settlement' then 1
   when 'owner_cross_tenant_update' then 0
   when 'owner_cross_tenant_rpc_blocked' then 1
   when 'owner_cannot_insert_approved_settlement' then 1
   when 'viewer_reads_own_org_only' then 1
   when 'viewer_update_blocked' then 0
   when 'viewer_insert_blocked' then 1
   when 'outsider_reads_none' then 0
   when 'outsider_write_context_blocked' then 1
   when 'platform_support_reads_no_finance' then 0
   else -1 end;
 if failures is not null then raise exception 'Tenant isolation/write regression failed: %',failures; end if;
end $$;
select test,result,'PASS' status from qa_tenant_results order by test;
rollback;
