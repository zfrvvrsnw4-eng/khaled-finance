-- Paymob duplicate-charge platform-owner review workflow regression.
-- Development only. Synthetic fixtures are created and rolled back in this transaction.
begin;
create temporary table qa_results(test_name text primary key,result text not null) on commit drop;
grant all on qa_results to authenticated;

do $$
declare
  v_admin uuid;
  v_org uuid:=gen_random_uuid();
  v_order uuid:=gen_random_uuid();
  v_alert uuid:=gen_random_uuid();
  v_unverified uuid:=gen_random_uuid();
  v_user uuid;
  v_plan uuid;
  v_count integer;
  v_status text;
  v_ref text;
  v_refund_amount bigint;
begin
  select user_id into v_admin from public.platform_admins where role='owner' order by created_at limit 1;
  select id into v_user from auth.users limit 1;
  select id into v_plan from public.subscription_plans where active=true and price_minor>0 and currency='EGP' order by price_minor limit 1;
  if v_admin is null or v_user is null or v_plan is null then
    raise exception 'QA prerequisites missing: platform owner, auth user, or active paid plan';
  end if;

  insert into public.organizations(id,legal_name,display_name)
  values(v_org,'QA Paymob Admin Workflow','QA Paymob Admin Workflow');
  insert into public.subscription_payment_orders(
    id,organization_id,plan_id,created_by,special_reference,paymob_order_id,amount_minor,currency,status
  ) values(v_order,v_org,v_plan,v_user,v_order::text,'qa-admin-'||v_order::text,100000,'EGP','succeeded');
  insert into public.paymob_duplicate_charge_alerts(
    id,organization_id,payment_order_id,provider_transaction_id,provider_event_id,amount_minor,currency
  ) values
    (v_alert,v_org,v_order,'qa-duplicate-'||v_alert,'qa-event-'||v_alert,100000,'EGP'),
    (v_unverified,v_org,v_order,'qa-unverified-'||v_alert,'qa-unverified-event-'||v_alert,100000,'EGP');

  perform set_config('request.jwt.claim.sub',v_admin::text,true);
  execute 'set local role authenticated';
  select count(*) into v_count from public.admin_list_paymob_duplicate_charge_alerts() where alert_id=v_alert;
  if v_count<>1 then raise exception 'FAIL: platform owner cannot list alert'; end if;
  insert into qa_results values('Platform owner can list alert through public invoker RPC','PASS');

  perform public.admin_review_paymob_duplicate_charge_alert(v_alert,'refund_requested','QA: manual refund request submitted');
  perform public.admin_confirm_paymob_duplicate_refund(v_alert,'qa-refund-'||v_alert,65000,'QA: provider dashboard confirms partial refund');
  reset role;

  select status,provider_refund_transaction_id,refund_amount_minor
  into v_status,v_ref,v_refund_amount
  from public.paymob_duplicate_charge_alerts where id=v_alert;
  if v_status<>'refunded' or v_ref<>'qa-refund-'||v_alert or v_refund_amount<>65000 then
    raise exception 'FAIL: refund confirmation evidence not persisted';
  end if;
  select count(*) into v_count from public.platform_audit_logs
  where target_id=v_alert and action in ('paymob_duplicate_charge_reviewed','paymob_duplicate_charge_refund_confirmed');
  if v_count<>2 then raise exception 'FAIL: expected two audit events'; end if;
  insert into qa_results values('Manual review and verified partial refund are persisted and audited','PASS');

  execute 'set local role authenticated';
  begin
    perform count(*) from public.paymob_duplicate_charge_alerts;
    raise exception 'FAIL: authenticated direct table read unexpectedly succeeded';
  exception when insufficient_privilege then
    insert into qa_results values('Direct authenticated reads of alert table are denied','PASS');
  end;
  reset role;

  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
  execute 'set local role authenticated';
  begin
    perform public.admin_list_paymob_duplicate_charge_alerts();
    raise exception 'FAIL: non-owner unexpectedly listed alerts';
  exception when insufficient_privilege then
    insert into qa_results values('Non-owner is denied by private platform-owner guard','PASS');
  end;
  reset role;

  begin
    update public.paymob_duplicate_charge_alerts set status='refunded' where id=v_unverified;
    raise exception 'FAIL: unverified refund status unexpectedly accepted';
  exception when check_violation then
    insert into qa_results values('Refunded status requires provider reference, amount, and timestamp','PASS');
  end;
end $$;

select test_name,result from qa_results order by test_name;
rollback;
