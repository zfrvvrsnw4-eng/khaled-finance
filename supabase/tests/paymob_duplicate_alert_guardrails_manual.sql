-- Paymob duplicate-alert workflow input and state-transition guardrails.
-- Development only; synthetic fixtures are rolled back.
begin;
create temporary table qa_results(test_name text primary key,result text not null) on commit drop;
do $$
declare
  v_admin uuid; v_org uuid:=gen_random_uuid(); v_order uuid:=gen_random_uuid();
  v_alert uuid:=gen_random_uuid(); v_user uuid; v_plan uuid; v_failed boolean;
begin
  select user_id into v_admin from public.platform_admins where role='owner' order by created_at limit 1;
  select id into v_user from auth.users limit 1;
  select id into v_plan from public.subscription_plans where active and price_minor>0 and currency='EGP' order by price_minor limit 1;
  if v_admin is null or v_user is null or v_plan is null then raise exception 'QA prerequisites missing'; end if;
  insert into public.organizations(id,legal_name,display_name) values(v_org,'QA Paymob Guardrails','QA Paymob Guardrails');
  insert into public.subscription_payment_orders(id,organization_id,plan_id,provider,created_by,special_reference,paymob_order_id,amount_minor,currency,status,provider_transaction_id,paid_at)
  values(v_order,v_org,v_plan,'paymob',v_user,v_order::text,'qa-guard-'||v_order::text,100000,'EGP','succeeded','qa-original-'||v_order,now());
  insert into public.paymob_duplicate_charge_alerts(id,organization_id,payment_order_id,provider_transaction_id,provider_event_id,amount_minor,currency)
  values(v_alert,v_org,v_order,'qa-dup-'||v_alert,'qa-evt-'||v_alert,100000,'EGP');
  perform set_config('request.jwt.claim.sub',v_admin::text,true);
  execute 'set local role authenticated';

  v_failed:=false;
  begin perform public.admin_review_paymob_duplicate_charge_alert(v_alert,'refunded','Invalid transition test'); exception when sqlstate '22023' then v_failed:=true; end;
  if not v_failed then raise exception 'FAIL: unsupported review status accepted'; end if;
  insert into qa_results values('Unsupported review transition is rejected','PASS');

  v_failed:=false;
  begin perform public.admin_review_paymob_duplicate_charge_alert(v_alert,'refund_requested','no'); exception when sqlstate '22023' then v_failed:=true; end;
  if not v_failed then raise exception 'FAIL: short review note accepted'; end if;
  insert into qa_results values('Short review note is rejected','PASS');

  v_failed:=false;
  begin perform public.admin_confirm_paymob_duplicate_refund(v_alert,'qa-refund-too-early',50000,'QA early confirmation attempt'); exception when no_data_found then v_failed:=true; end;
  if not v_failed then raise exception 'FAIL: refund confirmation before review accepted'; end if;
  insert into qa_results values('Refund cannot be confirmed before refund-request state','PASS');

  perform public.admin_review_paymob_duplicate_charge_alert(v_alert,'refund_requested','QA request for validation tests');
  v_failed:=false;
  begin perform public.admin_confirm_paymob_duplicate_refund(v_alert,'qa-refund-overcharge',100001,'QA over-refund amount attempt'); exception when sqlstate '22023' then v_failed:=true; end;
  if not v_failed then raise exception 'FAIL: refund greater than duplicate charge accepted'; end if;
  insert into qa_results values('Refund above duplicate charge amount is rejected','PASS');
  reset role;
end $$;
select test_name,result from qa_results order by test_name;
rollback;
