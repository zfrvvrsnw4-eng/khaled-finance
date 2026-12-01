-- Run ONLY against khaled-finance-commercial-dev.
-- Verifies server-side project-count caps for Starter and Professional.
-- All Auth, organization, subscription, membership, and project fixtures roll back.
begin;

create temp table project_limit_qa(
  test text primary key,
  result boolean,
  expected boolean
);

do $qa$
declare
  v_user uuid := gen_random_uuid();
  v_org uuid;
  v_starter uuid;
  v_professional uuid;
  v_blocked boolean;
  i integer;
begin
  select id into v_starter
  from public.subscription_plans
  where code='starter_monthly' and active
  limit 1;
  select id into v_professional
  from public.subscription_plans
  where code='professional_monthly' and active
  limit 1;
  if v_starter is null or v_professional is null then
    raise exception 'Starter/Professional plans missing';
  end if;

  insert into auth.users(
    id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,
    created_at,updated_at,is_sso_user,is_anonymous
  )
  values(
    v_user,'authenticated','authenticated',
    'project-limit-'||replace(v_user::text,'-','')||'@kfinvalid.test',
    now(),'{}','{}',now(),now(),false,false
  );

  insert into public.organizations(
    legal_name,display_name,country_code,default_currency,timezone,status
  )
  values(
    'QA Project Limit Check','QA Project Limit Check',
    'EG','EGP','Africa/Cairo','active'
  )
  returning id into v_org;

  insert into public.subscriptions(
    organization_id,plan_id,status,current_period_start,current_period_end,provider
  )
  values(v_org,v_starter,'active',now(),now()+interval '1 month','manual');

  insert into public.organization_members(organization_id,user_id,role,status)
  values(v_org,v_user,'operator','active');

  perform set_config('request.jwt.claim.sub',v_user::text,true);
  perform set_config(
    'request.jwt.claims',
    jsonb_build_object('sub',v_user::text,'role','authenticated')::text,
    true
  );

  for i in 1..5 loop
    insert into public.projects(project_name,organization_id,project_type)
    values('QA Starter project '||i,v_org,'other');
  end loop;
  insert into project_limit_qa values('starter_allows_five_projects',true,true);

  v_blocked := false;
  begin
    insert into public.projects(project_name,organization_id,project_type)
    values('QA Starter project 6',v_org,'other');
  exception when check_violation then
    v_blocked := true;
  end;
  insert into project_limit_qa values('starter_blocks_sixth_project',v_blocked,true);

  update public.subscriptions
  set plan_id=v_professional
  where organization_id=v_org;

  for i in 6..30 loop
    insert into public.projects(project_name,organization_id,project_type)
    values('QA Professional project '||i,v_org,'other');
  end loop;
  insert into project_limit_qa values('professional_allows_thirty_total_projects',true,true);

  v_blocked := false;
  begin
    insert into public.projects(project_name,organization_id,project_type)
    values('QA Professional project 31',v_org,'other');
  exception when check_violation then
    v_blocked := true;
  end;
  insert into project_limit_qa values('professional_blocks_thirty_first_project',v_blocked,true);
end;
$qa$;

do $qa$
declare
  v_failures text;
begin
  select string_agg(test,', ' order by test)
  into v_failures
  from project_limit_qa
  where result is distinct from expected;

  if v_failures is not null then
    raise exception 'Project limit QA failed: %',v_failures;
  end if;
end;
$qa$;

select test,result,expected,'PASS' as status
from project_limit_qa
order by test;

rollback;
