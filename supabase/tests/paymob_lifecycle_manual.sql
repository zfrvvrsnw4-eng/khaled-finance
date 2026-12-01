-- Paymob subscription payment lifecycle regression checks.
-- Development only. Every fixture is rolled back; never run against Production.
begin;
do $$
declare
  v_user uuid;
  v_org uuid := gen_random_uuid();
  v_order uuid := gen_random_uuid();
  v_plan uuid := '0aa11672-34cc-4497-9652-4de7493fb8f6'; -- active Starter monthly plan in Development
  v_failed jsonb;
  v_success jsonb;
  v_duplicate jsonb;
  v_second_success jsonb;
  v_period_end timestamptz;
  v_order_status text;
  v_transaction_id text;
  v_event_count integer;
begin
  select id into v_user from auth.users limit 1;
  if v_user is null then raise exception 'QA prerequisite: no Auth user'; end if;

  insert into public.organizations(id, legal_name, display_name)
  values (v_org, 'QA Paymob Lifecycle Test', 'QA Paymob Lifecycle');

  insert into public.subscription_payment_orders(
    id, organization_id, plan_id, created_by, special_reference,
    paymob_order_id, amount_minor, currency, status
  ) values (
    v_order, v_org, v_plan, v_user, v_order::text,
    'qa-paymob-order-' || v_order::text, 99900, 'EGP', 'pending'
  );

  v_failed := public.process_paymob_subscription_payment(
    v_order, 'qa-event-failed-' || v_order, 'qa-paymob-order-' || v_order::text,
    'qa-tx-failed-' || v_order, 99900, 'EGP', false, repeat('a',64)
  );
  if v_failed->>'status' <> 'pending' then raise exception 'FAIL: failed attempt must remain retryable'; end if;

  v_success := public.process_paymob_subscription_payment(
    v_order, 'qa-event-success-' || v_order, 'qa-paymob-order-' || v_order::text,
    'qa-tx-success-' || v_order, 99900, 'EGP', true, repeat('b',64)
  );
  if v_success->>'status' <> 'succeeded' then raise exception 'FAIL: valid success did not activate subscription'; end if;

  select current_period_end into v_period_end from public.subscriptions where organization_id=v_org;
  if v_period_end is null or v_period_end <= now() then raise exception 'FAIL: subscription period not extended'; end if;

  v_duplicate := public.process_paymob_subscription_payment(
    v_order, 'qa-event-success-' || v_order, 'qa-paymob-order-' || v_order::text,
    'qa-tx-success-' || v_order, 99900, 'EGP', true, repeat('b',64)
  );
  if v_duplicate->>'duplicate' <> 'true' then raise exception 'FAIL: repeated provider event not idempotent'; end if;

  v_second_success := public.process_paymob_subscription_payment(
    v_order, 'qa-event-second-success-' || v_order, 'qa-paymob-order-' || v_order::text,
    'qa-tx-second-success-' || v_order, 99900, 'EGP', true, repeat('c',64)
  );
  select current_period_end into v_period_end from public.subscriptions where organization_id=v_org;
  select status, provider_transaction_id into v_order_status, v_transaction_id
  from public.subscription_payment_orders where id=v_order;
  select count(*) into v_event_count from public.billing_events where organization_id=v_org;

  if v_second_success->>'duplicate' <> 'true' then raise exception 'FAIL: second success must not extend twice'; end if;
  if v_order_status <> 'succeeded' or v_transaction_id <> 'qa-tx-success-' || v_order::text then
    raise exception 'FAIL: original captured transaction reference changed';
  end if;
  if v_event_count <> 3 then raise exception 'FAIL: expected three audit events, got %', v_event_count; end if;

  raise notice 'PASS: failed attempt retryable';
  raise notice 'PASS: successful payment activates subscription once';
  raise notice 'PASS: identical callback idempotent';
  raise notice 'PASS: second distinct success does not extend subscription twice';
  raise notice 'PASS: payment events retained for audit';
end $$;
rollback;
