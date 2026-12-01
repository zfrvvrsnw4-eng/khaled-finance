-- Paymob subscription payment lifecycle regression checks.
-- Development only. Every fixture is rolled back; never run against Production.
begin;
create temporary table qa_paymob_assertions (assertion text primary key, status text not null) on commit drop;

do $$
declare
  v_user uuid;
  v_org uuid := gen_random_uuid();
  v_order uuid := gen_random_uuid();
  v_plan uuid := '0aa11672-34cc-4497-9652-4de7493fb8f6'; -- active Starter monthly plan in Development
  v_failed jsonb;
  v_success jsonb;
  v_duplicate jsonb;
  v_replay jsonb;
  v_second_success jsonb;
  v_period_end timestamptz;
  v_order_status text;
  v_transaction_id text;
  v_event_count integer;
  v_alert_count integer;
  v_event_type text;
begin
  select id into v_user from auth.users limit 1;
  if v_user is null then raise exception 'QA prerequisite: no Auth user'; end if;

  insert into public.organizations(id, legal_name, display_name)
  values (v_org, 'QA Paymob Duplicate Capture', 'QA Paymob Duplicate Capture');
  insert into public.subscription_payment_orders(
    id, organization_id, plan_id, created_by, special_reference,
    paymob_order_id, amount_minor, currency, status
  ) values (
    v_order, v_org, v_plan, v_user, v_order::text,
    'qa-paymob-order-' || v_order::text, 99900, 'EGP', 'pending'
  );

  v_failed := public.process_paymob_subscription_payment(
    v_order, 'qa-failed-' || v_order, 'qa-paymob-order-' || v_order::text,
    'qa-tx-failed-' || v_order, 99900, 'EGP', false, repeat('a',64)
  );
  if v_failed->>'status' <> 'pending' then raise exception 'FAIL: failed attempt must remain retryable'; end if;
  insert into qa_paymob_assertions values ('Failed attempt remains retryable','PASS');

  v_success := public.process_paymob_subscription_payment(
    v_order, 'qa-success-' || v_order, 'qa-paymob-order-' || v_order::text,
    'qa-tx-first-' || v_order, 99900, 'EGP', true, repeat('b',64)
  );
  if v_success->>'status' <> 'succeeded' then raise exception 'FAIL: first success did not activate'; end if;
  select current_period_end into v_period_end from public.subscriptions where organization_id=v_org;
  if v_period_end is null or v_period_end <= now() then raise exception 'FAIL: subscription period not set'; end if;
  insert into qa_paymob_assertions values ('First successful capture activates subscription','PASS');

  v_duplicate := public.process_paymob_subscription_payment(
    v_order, 'qa-success-' || v_order, 'qa-paymob-order-' || v_order::text,
    'qa-tx-first-' || v_order, 99900, 'EGP', true, repeat('b',64)
  );
  if v_duplicate->>'duplicate' <> 'true' then raise exception 'FAIL: same event is not idempotent'; end if;
  insert into qa_paymob_assertions values ('Repeated callback is idempotent','PASS');

  v_replay := public.process_paymob_subscription_payment(
    v_order, 'qa-replay-' || v_order, 'qa-paymob-order-' || v_order::text,
    'qa-tx-first-' || v_order, 99900, 'EGP', true, repeat('d',64)
  );
  if v_replay->>'duplicate' <> 'true' or v_replay->>'duplicate_charge' <> 'false' then
    raise exception 'FAIL: replayed original transaction was classified as a second capture';
  end if;
  select event_type into v_event_type from public.billing_events
  where provider='paymob' and provider_event_id='qa-replay-' || v_order;
  if v_event_type <> 'subscription_payment_replayed' then
    raise exception 'FAIL: replay event was not classified separately';
  end if;
  insert into qa_paymob_assertions values ('Distinct callback event for original transaction is not a duplicate charge','PASS');

  v_second_success := public.process_paymob_subscription_payment(
    v_order, 'qa-second-success-' || v_order, 'qa-paymob-order-' || v_order::text,
    'qa-tx-second-' || v_order, 99900, 'EGP', true, repeat('c',64)
  );
  if v_second_success->>'duplicate_charge' <> 'true'
     or v_second_success->>'action_required' <> 'manual_reconciliation'
     or coalesce(v_second_success->>'alert_id','') = '' then
    raise exception 'FAIL: distinct second capture did not create a manual review alert';
  end if;
  select count(*) into v_alert_count from public.paymob_duplicate_charge_alerts
  where payment_order_id=v_order and provider_transaction_id='qa-tx-second-' || v_order;
  if v_alert_count <> 1 then raise exception 'FAIL: expected one duplicate capture alert, got %',v_alert_count; end if;
  insert into qa_paymob_assertions values ('Distinct second capture creates one manual review alert','PASS');

  select current_period_end into v_period_end from public.subscriptions where organization_id=v_org;
  select status, provider_transaction_id into v_order_status, v_transaction_id
  from public.subscription_payment_orders where id=v_order;
  if v_order_status <> 'succeeded' or v_transaction_id <> 'qa-tx-first-' || v_order then
    raise exception 'FAIL: original successful payment reference was overwritten';
  end if;
  insert into qa_paymob_assertions values ('Second capture does not overwrite original payment','PASS');

  select event_type into v_event_type from public.billing_events
  where provider='paymob' and provider_event_id='qa-second-success-' || v_order;
  if v_event_type <> 'duplicate_charge_detected' then raise exception 'FAIL: duplicate event not classified'; end if;
  select count(*) into v_event_count from public.billing_events where organization_id=v_org;
  if v_event_count <> 4 then raise exception 'FAIL: expected four provider event rows, got %',v_event_count; end if;
  insert into qa_paymob_assertions values ('Duplicate capture classified in billing audit trail','PASS');
end $$;

select assertion,status from qa_paymob_assertions order by assertion;
rollback;
