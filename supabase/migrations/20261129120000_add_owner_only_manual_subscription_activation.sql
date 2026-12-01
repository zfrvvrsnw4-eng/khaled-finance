-- Subscription administration foundation: manual activation is owner-only and audited.
-- Payment gateway checkout/webhooks are intentionally not enabled by this migration.
begin;

insert into public.subscription_plans
  (code, name, billing_interval, price_minor, currency, limits, features, active)
values
  ('monthly', 'الاشتراك الشهري', 'month', 0, 'EGP',
   '{"users":10,"projects":100}'::jsonb,
   '{"accounting":true,"investments":true,"reports":true}'::jsonb,
   false),
  ('yearly', 'الاشتراك السنوي', 'year', 0, 'EGP',
   '{"users":10,"projects":100}'::jsonb,
   '{"accounting":true,"investments":true,"reports":true}'::jsonb,
   false)
on conflict (code) do nothing;

create or replace function public.admin_activate_subscription(
  p_organization_id uuid,
  p_plan_code text,
  p_note text
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, private, pg_temp
as $function$
declare
  v_plan public.subscription_plans%rowtype;
  v_subscription_id uuid;
  v_now timestamptz := clock_timestamp();
  v_end timestamptz;
begin
  if auth.uid() is null or not private.is_platform_owner() then
    raise exception 'Platform owner permission required' using errcode = '42501';
  end if;

  if length(trim(coalesce(p_note, ''))) not between 5 and 500 then
    raise exception 'A reason between 5 and 500 characters is required' using errcode = '22023';
  end if;

  select * into v_plan
  from public.subscription_plans
  where code = p_plan_code
    and billing_interval in ('month', 'year')
    and active = true
  for share;

  if not found then
    raise exception 'Selected subscription plan is not active' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.organizations
    where id = p_organization_id and status = 'active'
  ) then
    raise exception 'Active organization not found' using errcode = '22023';
  end if;

  v_end := case
    when v_plan.billing_interval = 'month' then v_now + interval '1 month'
    else v_now + interval '1 year'
  end;

  insert into public.subscriptions (
    organization_id, plan_id, status, trial_started_at, trial_ends_at,
    current_period_start, current_period_end, cancel_at_period_end,
    provider, provider_customer_id, provider_subscription_id
  ) values (
    p_organization_id, v_plan.id, 'active', null, null,
    v_now, v_end, false, 'manual', null, null
  )
  on conflict (organization_id) do update set
    plan_id = excluded.plan_id,
    status = 'active',
    trial_started_at = null,
    trial_ends_at = null,
    current_period_start = excluded.current_period_start,
    current_period_end = excluded.current_period_end,
    cancel_at_period_end = false,
    provider = 'manual',
    provider_customer_id = null,
    provider_subscription_id = null,
    updated_at = v_now
  returning id into v_subscription_id;

  insert into public.platform_audit_logs (
    actor_user_id, action, target_type, target_id, metadata
  ) values (
    auth.uid(), 'manual_subscription_activation', 'subscription', v_subscription_id,
    jsonb_build_object(
      'organization_id', p_organization_id,
      'plan_code', v_plan.code,
      'period_start', v_now,
      'period_end', v_end,
      'note', trim(p_note),
      'payment_collected_by_gateway', false
    )
  );

  return v_subscription_id;
end;
$function$;

revoke all on function public.admin_activate_subscription(uuid, text, text) from public, anon;
grant execute on function public.admin_activate_subscription(uuid, text, text) to authenticated;

commit;
