-- Platform-owner manual subscription activation authorization regression.
-- Development only; synthetic organizations and subscriptions are rolled back.
begin;
create temporary table qa_results(test_name text primary key,result text not null) on commit drop;
grant all on qa_results to authenticated;

do $$
declare
  v_admin uuid; v_user uuid; v_plan_code text;
  v_org uuid:=gen_random_uuid(); v_denied_org uuid:=gen_random_uuid();
  v_subscription uuid; v_count integer;
begin
  select user_id into v_admin from public.platform_admins where role='owner' order by created_at limit 1;
  select id into v_user from auth.users limit 1;
  select code into v_plan_code from public.subscription_plans
  where active and price_minor>0 and billing_interval='month' order by price_minor limit 1;
  if v_admin is null or v_user is null or v_plan_code is null then raise exception 'QA prerequisites missing'; end if;

  insert into public.organizations(id,legal_name,display_name) values
    (v_org,'QA Activation','QA Activation'),
    (v_denied_org,'QA Denied Activation','QA Denied Activation');

  perform set_config('request.jwt.claim.sub',v_admin::text,true);
  execute 'set local role authenticated';
  v_subscription:=public.admin_activate_subscription(v_org,v_plan_code,'QA rollback-only activation');
  reset role;
  select count(*) into v_count from public.subscriptions
  where id=v_subscription and organization_id=v_org and status='active';
  if v_count<>1 then raise exception 'FAIL: owner activation did not create subscription'; end if;
  select count(*) into v_count from public.platform_audit_logs
  where target_id=v_subscription and action='manual_subscription_activation';
  if v_count<>1 then raise exception 'FAIL: activation audit record missing'; end if;
  insert into qa_results values('Platform owner can activate and audit subscription','PASS');

  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
  execute 'set local role authenticated';
  begin
    perform public.admin_activate_subscription(v_denied_org,v_plan_code,'QA unauthorized activation');
    raise exception 'FAIL: non-owner unexpectedly activated subscription';
  exception when insufficient_privilege then
    insert into qa_results values('Non-owner cannot activate subscription','PASS');
  end;
  reset role;
  select count(*) into v_count from public.subscriptions where organization_id=v_denied_org;
  if v_count<>0 then raise exception 'FAIL: denied request created subscription'; end if;
  insert into qa_results values('Denied activation makes no subscription changes','PASS');
end $$;

select test_name,result from qa_results order by test_name;
rollback;
