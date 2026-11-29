begin;

create table if not exists public.subscription_payment_orders (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  plan_id uuid not null references public.subscription_plans(id) on delete restrict,
  created_by uuid not null references auth.users(id) on delete restrict,
  provider text not null default 'paymob' check (provider = 'paymob'),
  special_reference text not null unique,
  paymob_intention_id text,
  paymob_order_id text unique,
  provider_transaction_id text unique,
  amount_minor bigint not null check (amount_minor > 0),
  currency char(3) not null default 'EGP' check (currency = 'EGP'),
  status text not null default 'pending' check (status in ('pending','succeeded','failed','expired')),
  expires_at timestamptz not null default (now() + interval '45 minutes'),
  paid_at timestamptz,
  failure_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists subscription_payment_orders_org_created_idx
  on public.subscription_payment_orders (organization_id, created_at desc);

alter table public.subscription_payment_orders enable row level security;

drop policy if exists subscription_payment_orders_owner_read on public.subscription_payment_orders;
create policy subscription_payment_orders_owner_read
on public.subscription_payment_orders
for select to authenticated
using (
  exists (
    select 1 from public.organization_members m
    where m.organization_id = subscription_payment_orders.organization_id
      and m.user_id = auth.uid()
      and m.role = 'organization_owner'
      and m.status = 'active'
  )
);

revoke all on public.subscription_payment_orders from anon, authenticated;
grant select on public.subscription_payment_orders to authenticated;
grant all on public.subscription_payment_orders to service_role;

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
set search_path = public, pg_temp
as $$
declare
  v_order public.subscription_payment_orders%rowtype;
  v_plan public.subscription_plans%rowtype;
  v_rows integer;
  v_start timestamptz;
  v_end timestamptz;
begin
  if coalesce(p_provider_event_id, '') = '' or coalesce(p_transaction_id, '') = '' then
    raise exception 'Missing Paymob transaction identifiers' using errcode = '22023';
  end if;

  select * into v_order
  from public.subscription_payment_orders
  where id = p_payment_order_id
  for update;

  if not found then
    raise exception 'Subscription payment order not found' using errcode = 'P0002';
  end if;

  if v_order.provider <> 'paymob'
     or v_order.paymob_order_id is null
     or v_order.paymob_order_id <> p_paymob_order_id
     or v_order.amount_minor <> p_amount_minor
     or v_order.currency <> p_currency then
    raise exception 'Paymob payment details do not match the pending order' using errcode = '22023';
  end if;

  insert into public.billing_events
    (organization_id, provider, provider_event_id, event_type, payload_hash, processed_at)
  values
    (v_order.organization_id, 'paymob', p_provider_event_id,
     case when p_success then 'subscription_payment_succeeded' else 'subscription_payment_failed' end,
     p_payload_hash, now())
  on conflict (provider, provider_event_id) do nothing;

  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('ok', true, 'duplicate', true, 'status', v_order.status);
  end if;

  if not p_success then
    if v_order.status = 'pending' then
      update public.subscription_payment_orders
      set status = 'failed', provider_transaction_id = p_transaction_id,
          failure_reason = 'Paymob reported an unsuccessful payment',
          updated_at = now()
      where id = v_order.id;
    end if;
    return jsonb_build_object('ok', true, 'duplicate', false, 'status', 'failed');
  end if;

  if v_order.status = 'succeeded' then
    return jsonb_build_object('ok', true, 'duplicate', true, 'status', 'succeeded');
  end if;
  if v_order.status <> 'pending' or v_order.expires_at < now() then
    raise exception 'Subscription payment order is not payable' using errcode = '55000';
  end if;

  select * into v_plan from public.subscription_plans where id = v_order.plan_id and active = true;
  if not found or v_plan.price_minor <> v_order.amount_minor or v_plan.currency <> v_order.currency then
    raise exception 'Subscription plan changed after checkout creation' using errcode = '22023';
  end if;

  select case
    when s.status = 'active' and s.current_period_end > now() then s.current_period_end
    else now()
  end
  into v_start
  from public.subscriptions s
  where s.organization_id = v_order.organization_id;

  if v_start is null then v_start := now(); end if;
  v_end := case v_plan.billing_interval
    when 'year' then v_start + interval '1 year'
    else v_start + interval '1 month'
  end;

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
    plan_id = excluded.plan_id,
    status = 'active',
    trial_started_at = null,
    trial_ends_at = null,
    current_period_start = excluded.current_period_start,
    current_period_end = excluded.current_period_end,
    cancel_at_period_end = false,
    provider = 'paymob',
    provider_subscription_id = null,
    updated_at = now();

  return jsonb_build_object('ok', true, 'duplicate', false, 'status', 'succeeded',
    'current_period_end', v_end);
end;
$$;

revoke all on function public.process_paymob_subscription_payment(uuid,text,text,text,bigint,text,boolean,text) from public, anon, authenticated;
grant execute on function public.process_paymob_subscription_payment(uuid,text,text,text,bigint,text,boolean,text) to service_role;

commit;
