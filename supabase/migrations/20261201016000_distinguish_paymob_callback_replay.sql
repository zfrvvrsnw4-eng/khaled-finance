-- Prevent a replay of the original Paymob transaction from being misclassified as a second capture.
create or replace function public.process_paymob_subscription_payment(
  p_payment_order_id uuid,
  p_provider_event_id text,
  p_paymob_order_id text,
  p_transaction_id text,
  p_amount_minor bigint,
  p_currency text,
  p_success boolean,
  p_payload_hash text
)
returns jsonb
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'pg_temp'
as $function$
declare
  v_order public.subscription_payment_orders%rowtype;
  v_plan public.subscription_plans%rowtype;
  v_rows integer;
  v_start timestamptz;
  v_end timestamptz;
  v_alert_id uuid;
  v_event_type text;
begin
  if coalesce(p_provider_event_id, '') = '' or coalesce(p_transaction_id, '') = '' then
    raise exception 'Missing Paymob transaction identifiers' using errcode = '22023';
  end if;

  select * into v_order from public.subscription_payment_orders
  where id = p_payment_order_id for update;
  if not found then raise exception 'Subscription payment order not found' using errcode = 'P0002'; end if;

  if v_order.provider <> 'paymob' or v_order.paymob_order_id is null
     or v_order.paymob_order_id <> p_paymob_order_id
     or v_order.amount_minor <> p_amount_minor or v_order.currency <> p_currency then
    raise exception 'Paymob payment details do not match the pending order' using errcode = '22023';
  end if;

  v_event_type := case
    when p_success and v_order.status = 'succeeded'
      and p_transaction_id = v_order.provider_transaction_id then 'subscription_payment_replayed'
    when p_success and v_order.status = 'succeeded' then 'duplicate_charge_detected'
    when p_success then 'subscription_payment_succeeded'
    else 'subscription_payment_failed'
  end;

  insert into public.billing_events
    (organization_id, provider, provider_event_id, event_type, payload_hash, processed_at)
  values
    (v_order.organization_id, 'paymob', p_provider_event_id,
     v_event_type, p_payload_hash, now())
  on conflict (provider, provider_event_id) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('ok', true, 'duplicate', true, 'status', v_order.status);
  end if;

  -- A second callback carrying the original captured transaction ID is only
  -- a replay, not evidence of a second charge.
  if p_success and v_order.status = 'succeeded'
     and p_transaction_id = v_order.provider_transaction_id then
    return jsonb_build_object(
      'ok', true, 'duplicate', true, 'duplicate_charge', false, 'status', 'succeeded'
    );
  end if;

  -- Failed attempts remain retryable while the Paymob intention is open.
  if not p_success then
    if v_order.status = 'pending' then
      update public.subscription_payment_orders
      set failure_reason = 'The latest Paymob attempt failed; the checkout remains open for retry',
          updated_at = now()
      where id = v_order.id;
    end if;
    return jsonb_build_object('ok', true, 'duplicate', false, 'status', v_order.status);
  end if;

  -- A distinct successful provider transaction against an already-paid order is
  -- a possible duplicate capture. Never extend the subscription a second time.
  if v_order.status = 'succeeded' then
    insert into public.paymob_duplicate_charge_alerts
      (organization_id, payment_order_id, provider_transaction_id, provider_event_id, amount_minor, currency)
    values
      (v_order.organization_id, v_order.id, p_transaction_id, p_provider_event_id, p_amount_minor, p_currency)
    on conflict (provider_transaction_id) do nothing
    returning id into v_alert_id;

    return jsonb_build_object(
      'ok', true,
      'duplicate', true,
      'duplicate_charge', true,
      'alert_id', v_alert_id,
      'status', 'succeeded',
      'action_required', 'manual_reconciliation'
    );
  end if;

  if v_order.status not in ('pending','failed') then
    raise exception 'Subscription payment order is not payable' using errcode = '55000';
  end if;

  select * into v_plan from public.subscription_plans where id = v_order.plan_id and active = true;
  if not found or v_plan.price_minor <> v_order.amount_minor or v_plan.currency <> v_order.currency then
    raise exception 'Subscription plan changed after checkout creation' using errcode = '22023';
  end if;

  select case when s.status = 'active' and s.current_period_end > now() then s.current_period_end else now() end
  into v_start from public.subscriptions s where s.organization_id = v_order.organization_id;
  if v_start is null then v_start := now(); end if;
  v_end := case v_plan.billing_interval when 'year' then v_start + interval '1 year' else v_start + interval '1 month' end;

  update public.subscription_payment_orders
  set status = 'succeeded', provider_transaction_id = p_transaction_id,
      paid_at = now(), failure_reason = null, updated_at = now()
  where id = v_order.id;

  insert into public.subscriptions
    (organization_id, plan_id, status, trial_started_at, trial_ends_at,
     current_period_start, current_period_end, cancel_at_period_end,
     provider, provider_customer_id, provider_subscription_id, updated_at)
  values
    (v_order.organization_id, v_order.plan_id, 'active', null, null,
     v_start, v_end, false, 'paymob', null, null, now())
  on conflict (organization_id) do update set
    plan_id = excluded.plan_id, status = 'active', trial_started_at = null, trial_ends_at = null,
    current_period_start = excluded.current_period_start, current_period_end = excluded.current_period_end,
    cancel_at_period_end = false, provider = 'paymob', provider_subscription_id = null, updated_at = now();

  return jsonb_build_object('ok', true, 'duplicate', false, 'status', 'succeeded', 'current_period_end', v_end);
end;
$function$;
