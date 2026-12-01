-- Manual RLS and onboarding regression test.
-- Run ONLY on the isolated development project. Every fixture is rolled back.
begin;
create temp table qa_results(test text primary key, result integer);
create temp table qa_baseline as
select (select count(*)::int from public.organizations) as organization_count,
       (select count(*)::int from public.subscriptions) as subscription_count;
grant insert, select on qa_results to authenticated;
grant select on qa_baseline to authenticated;

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('30000000-0000-4000-8000-000000000001','authenticated','authenticated','qa-owner@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('30000000-0000-4000-8000-000000000002','authenticated','authenticated','qa-accountant@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('30000000-0000-4000-8000-000000000003','authenticated','authenticated','qa-operator@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('30000000-0000-4000-8000-000000000004','authenticated','authenticated','qa-viewer@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('30000000-0000-4000-8000-000000000005','authenticated','authenticated','qa-outsider@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('30000000-0000-4000-8000-000000000006','authenticated','authenticated','qa-unverified@kfinvalid.test',null,'{}','{}',now(),now(),false,false),
('30000000-0000-4000-8000-000000000007','authenticated','authenticated','qa-platform-admin@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('30000000-0000-4000-8000-000000000008','authenticated','authenticated','qa-platform-support@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);

insert into public.organizations(id,legal_name,display_name) values
('40000000-0000-4000-8000-000000000001','QA Tenant A','Tenant A'),
('40000000-0000-4000-8000-000000000002','QA Tenant B','Tenant B');

-- Membership creation is guarded by the tenant's active plan; seed QA subscriptions first.
insert into public.subscriptions(organization_id,plan_id,status,current_period_start,current_period_end,provider)
select o.id,sp.id,'active',now(),now()+interval '1 month','manual'
from public.organizations o
cross join public.subscription_plans sp
where o.id in (
  '40000000-0000-4000-8000-000000000001',
  '40000000-0000-4000-8000-000000000002'
)
and sp.code='professional_monthly';

insert into public.platform_admins(user_id,role) values
('30000000-0000-4000-8000-000000000007','owner'),
('30000000-0000-4000-8000-000000000008','support');

insert into public.organization_members(organization_id,user_id,role,status) values
('40000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001','organization_owner','active'),
('40000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000002','accountant','active'),
('40000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000003','operator','active'),
('40000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000004','viewer','active');

set local role authenticated;
select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000001',true);
insert into qa_results select 'owner_visible_orgs',count(*)::int from public.organizations;
with changed as (update public.organizations set display_name='Owner update' where id='40000000-0000-4000-8000-000000000001' returning 1)
insert into qa_results select 'owner_update_own_org',count(*)::int from changed;
with changed as (update public.organizations set display_name='Cross tenant attack' where id='40000000-0000-4000-8000-000000000002' returning 1)
insert into qa_results select 'owner_cross_tenant_update',count(*)::int from changed;

select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000002',true);
insert into qa_results select 'accountant_visible_orgs',count(*)::int from public.organizations;
with changed as (update public.organizations set display_name='Accountant update' where id='40000000-0000-4000-8000-000000000001' returning 1)
insert into qa_results select 'accountant_org_update',count(*)::int from changed;
do $qa$ declare n integer := 0; begin
  begin
    update public.organization_members set status='suspended' where organization_id='40000000-0000-4000-8000-000000000001' and user_id='30000000-0000-4000-8000-000000000001';
    get diagnostics n = row_count;
  exception when insufficient_privilege then n := 0;
  end;
  insert into qa_results values ('accountant_membership_admin',n);
end $qa$;

select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000003',true);
insert into qa_results select 'operator_visible_orgs',count(*)::int from public.organizations;

select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000004',true);
insert into qa_results select 'viewer_visible_orgs',count(*)::int from public.organizations;
with changed as (update public.organizations set display_name='Viewer update' where id='40000000-0000-4000-8000-000000000002' returning 1)
insert into qa_results select 'viewer_org_update',count(*)::int from changed;

select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000005',true);
insert into qa_results select 'outsider_visible_orgs',count(*)::int from public.organizations;

select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000003',true);
select public.create_customer_organization('QA Three Legal','QA Three Display');
insert into qa_results select 'new_user_visible_after_onboarding',count(*)::int from public.organizations;
select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000006',true);
do $$ begin
  begin
    perform public.create_customer_organization('Unverified Legal','Unverified Org');
    raise exception 'Expected unverified email onboarding to be rejected';
  exception when sqlstate '28000' then
    insert into qa_results values ('unverified_email_blocked',1);
  end;
end $$;

select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000007',true);
insert into qa_results select 'platform_admin_visible_orgs',count(*)::int from public.organizations;
insert into qa_results select 'platform_admin_self_row',count(*)::int from public.platform_admins;
with changed as (update public.organizations set status='suspended' where id='40000000-0000-4000-8000-000000000001' returning 1)
insert into qa_results select 'platform_admin_update_org',count(*)::int from changed;

select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000008',true);
insert into qa_results select 'support_visible_orgs',count(*)::int from public.organizations;
with changed as (update public.organizations set status='active' where id='40000000-0000-4000-8000-000000000002' returning 1)
insert into qa_results select 'support_update_org_blocked',count(*)::int from changed;
insert into qa_results select 'support_can_read_subscriptions',count(*)::int from public.subscriptions;
do $$ declare n integer; begin
  begin
    update public.subscriptions set status='expired' where status='trialing';
    get diagnostics n = row_count;
    insert into qa_results values ('support_subscription_update_blocked',n);
  exception when insufficient_privilege then
    insert into qa_results values ('support_subscription_update_blocked',0);
  end;
end $$;

select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000003',true);
insert into qa_results
select 'new_user_has_14_day_trial',count(*)::int
from public.subscriptions s
join public.organizations o on o.id=s.organization_id
where s.status='trialing' and s.trial_ends_at=s.trial_started_at + interval '14 days';

reset role;

do $$
declare failures text;
begin
  select string_agg(test || '=' || result::text, ', ' order by test)
  into failures
  from qa_results
  where result <> case test
    when 'owner_visible_orgs' then 1
    when 'owner_update_own_org' then 1
    when 'owner_cross_tenant_update' then 0
    when 'accountant_visible_orgs' then 1
    when 'accountant_org_update' then 0
    when 'accountant_membership_admin' then 0
    when 'operator_visible_orgs' then 1
    when 'viewer_visible_orgs' then 1
    when 'viewer_org_update' then 0
    when 'outsider_visible_orgs' then 0
    when 'new_user_visible_after_onboarding' then 2
    when 'new_user_has_14_day_trial' then 1
    when 'unverified_email_blocked' then 1
    when 'platform_admin_visible_orgs' then (select organization_count + 3 from qa_baseline)
    when 'platform_admin_self_row' then 1
    when 'platform_admin_update_org' then 1
    when 'support_visible_orgs' then (select organization_count + 3 from qa_baseline)
    when 'support_update_org_blocked' then 0
    when 'support_can_read_subscriptions' then (select subscription_count + 3 from qa_baseline)
    when 'support_subscription_update_blocked' then 0
    else -1
  end;
  if failures is not null then
    raise exception 'Commercial RLS regression failed: %', failures;
  end if;
end $$;

select test, result, 'PASS' as status from qa_results order by test;
rollback;
