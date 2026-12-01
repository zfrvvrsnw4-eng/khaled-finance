-- Verify Paymob callback replay is distinct from a second successful capture.
-- Development only; all synthetic rows are rolled back.
begin;
create temporary table qa_results(test_name text primary key,result text not null) on commit drop;
do $$
declare
  v_org uuid:=gen_random_uuid(); v_order uuid:=gen_random_uuid(); v_user uuid;
  v_plan public.subscription_plans%rowtype;
  v_tx text:='qa-original-'||gen_random_uuid()::text;
  v_second_tx text:='qa-second-'||gen_random_uuid()::text;
  v_event_replay text:='qa-replay-event-'||gen_random_uuid()::text;
  v_event_second text:='qa-second-event-'||gen_random_uuid()::text;
  v_result jsonb; v_count integer; v_period_before timestamptz; v_period_after timestamptz;
begin
  select id into v_user from auth.users limit 1;
  select * into v_plan from public.subscription_plans where active and price_minor>0 and currency='EGP' order by price_minor limit 1;
  if v_user is null or v_plan.id is null then raise exception 'QA prerequisites missing'; end if;
  insert into public.organizations(id,legal_name,display_name) values(v_org,'QA Paymob Replay','QA Paymob Replay');
  insert into public.subscription_payment_orders(id,organization_id,plan_id,provider,created_by,special_reference,paymob_order_id,amount_minor,currency,status,provider_transaction_id,paid_at)
  values(v_order,v_org,v_plan.id,'paymob',v_user,v_order::text,'qa-order-'||v_order::text,v_plan.price_minor,'EGP','succeeded',v_tx,now());

  v_result:=public.process_paymob_subscription_payment(v_order,v_event_replay,'qa-order-'||v_order::text,v_tx,v_plan.price_minor,'EGP',true,'qa-replay-hash');
  if coalesce((v_result->>'duplicate_charge')::boolean,true) or coalesce((v_result->>'duplicate')::boolean,false) is false then
    raise exception 'FAIL: replay of original transaction misclassified: %',v_result;
  end if;
  insert into qa_results values('Replay of original successful transaction is not flagged as a new charge','PASS');

  select current_period_end into v_period_before from public.subscriptions where organization_id=v_org;
  v_result:=public.process_paymob_subscription_payment(v_order,v_event_second,'qa-order-'||v_order::text,v_second_tx,v_plan.price_minor,'EGP',true,'qa-second-hash');
  select current_period_end into v_period_after from public.subscriptions where organization_id=v_org;
  select count(*) into v_count from public.paymob_duplicate_charge_alerts where payment_order_id=v_order and provider_transaction_id=v_second_tx;
  if coalesce((v_result->>'duplicate_charge')::boolean,false) is false or v_count<>1 or v_period_after is distinct from v_period_before then
    raise exception 'FAIL: second distinct transaction not alerted or subscription extended: %',v_result;
  end if;
  insert into qa_results values('Distinct second successful capture creates alert without extending subscription','PASS');

  select count(*) into v_count from public.billing_events where provider='paymob' and provider_event_id in (v_event_replay,v_event_second);
  if v_count<>2 then raise exception 'FAIL: expected both distinct events to be retained'; end if;
  insert into qa_results values('Distinct provider events are retained for reconciliation','PASS');
end $$;
select test_name,result from qa_results order by test_name;
rollback;
