-- Harden Paymob alert admin RPCs and make the alert table explicitly fail closed.
-- Keep SECURITY DEFINER implementations in the non-exposed private schema.
-- Public PostgREST RPCs are SECURITY INVOKER wrappers with the same signatures.

create or replace function private.admin_list_paymob_duplicate_charge_alerts()
returns table (
  alert_id uuid,
  organization_id uuid,
  organization_name text,
  payment_order_id uuid,
  original_transaction_id text,
  duplicate_transaction_id text,
  provider_event_id text,
  amount_minor bigint,
  currency text,
  status text,
  detected_at timestamptz,
  resolved_at timestamptz,
  resolution_note text,
  provider_refund_transaction_id text,
  refund_amount_minor bigint,
  refund_confirmed_at timestamptz
)
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'private', 'pg_temp'
as $function$
begin
  if auth.uid() is null or not private.is_platform_owner() then
    raise exception 'Platform owner permission required' using errcode = '42501';
  end if;

  return query
  select a.id, a.organization_id, o.display_name, a.payment_order_id,
         po.provider_transaction_id, a.provider_transaction_id, a.provider_event_id,
         a.amount_minor, a.currency, a.status, a.detected_at, a.resolved_at,
         a.resolution_note, a.provider_refund_transaction_id, a.refund_amount_minor,
         a.refund_confirmed_at
  from public.paymob_duplicate_charge_alerts a
  join public.organizations o on o.id = a.organization_id
  join public.subscription_payment_orders po on po.id = a.payment_order_id
  order by case when a.status = 'requires_review' then 0
                when a.status = 'refund_requested' then 1 else 2 end,
           a.detected_at desc;
end;
$function$;

create or replace function private.admin_review_paymob_duplicate_charge_alert(
  p_alert_id uuid, p_status text, p_note text
)
returns uuid
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'private', 'pg_temp'
as $function$
declare v_org_id uuid; v_status text;
begin
  if auth.uid() is null or not private.is_platform_owner() then
    raise exception 'Platform owner permission required' using errcode = '42501';
  end if;
  if p_status not in ('no_refund_required','refund_requested') then
    raise exception 'Unsupported review status' using errcode = '22023';
  end if;
  if length(trim(coalesce(p_note,''))) not between 5 and 500 then
    raise exception 'A review note between 5 and 500 characters is required' using errcode = '22023';
  end if;

  update public.paymob_duplicate_charge_alerts
  set status = p_status, resolved_at = clock_timestamp(),
      resolution_note = trim(p_note), resolved_by = auth.uid()
  where id = p_alert_id and status = 'requires_review'
  returning organization_id, status into v_org_id, v_status;
  if not found then raise exception 'Alert not found or already reviewed' using errcode = 'P0002'; end if;

  insert into public.platform_audit_logs(actor_user_id, action, target_type, target_id, metadata)
  values (auth.uid(), 'paymob_duplicate_charge_reviewed', 'paymob_duplicate_charge_alert', p_alert_id,
    jsonb_build_object('organization_id',v_org_id,'status',v_status,'note',trim(p_note)));
  return p_alert_id;
end;
$function$;

create or replace function private.admin_confirm_paymob_duplicate_refund(
  p_alert_id uuid, p_refund_transaction_id text, p_refund_amount_minor bigint, p_note text
)
returns uuid
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'private', 'pg_temp'
as $function$
declare v_org_id uuid; v_charge_amount bigint;
begin
  if auth.uid() is null or not private.is_platform_owner() then
    raise exception 'Platform owner permission required' using errcode = '42501';
  end if;
  if length(trim(coalesce(p_refund_transaction_id,''))) not between 1 and 100 then
    raise exception 'A valid Paymob refund transaction reference is required' using errcode = '22023';
  end if;
  if length(trim(coalesce(p_note,''))) not between 5 and 500 then
    raise exception 'A confirmation note between 5 and 500 characters is required' using errcode = '22023';
  end if;

  select organization_id, amount_minor into v_org_id, v_charge_amount
  from public.paymob_duplicate_charge_alerts
  where id = p_alert_id and status = 'refund_requested'
  for update;
  if not found then raise exception 'Alert is not awaiting refund confirmation' using errcode = 'P0002'; end if;
  if p_refund_amount_minor is null or p_refund_amount_minor < 1 or p_refund_amount_minor > v_charge_amount then
    raise exception 'Refund amount must be positive and cannot exceed the duplicate charge' using errcode = '22023';
  end if;

  update public.paymob_duplicate_charge_alerts
  set status = 'refunded',
      provider_refund_transaction_id = trim(p_refund_transaction_id),
      refund_amount_minor = p_refund_amount_minor,
      refund_confirmed_at = clock_timestamp(),
      resolved_at = clock_timestamp(),
      resolution_note = left(coalesce(resolution_note,'') || E'\nRefund confirmed: ' || trim(p_note), 1000),
      resolved_by = auth.uid()
  where id = p_alert_id;

  insert into public.platform_audit_logs(actor_user_id, action, target_type, target_id, metadata)
  values (auth.uid(), 'paymob_duplicate_charge_refund_confirmed', 'paymob_duplicate_charge_alert', p_alert_id,
    jsonb_build_object('organization_id',v_org_id,'refund_transaction_id',trim(p_refund_transaction_id),
                       'refund_amount_minor',p_refund_amount_minor,'note',trim(p_note)));
  return p_alert_id;
end;
$function$;

revoke all on function private.admin_list_paymob_duplicate_charge_alerts() from public, anon;
revoke all on function private.admin_review_paymob_duplicate_charge_alert(uuid,text,text) from public, anon;
revoke all on function private.admin_confirm_paymob_duplicate_refund(uuid,text,bigint,text) from public, anon;
grant execute on function private.admin_list_paymob_duplicate_charge_alerts() to authenticated;
grant execute on function private.admin_review_paymob_duplicate_charge_alert(uuid,text,text) to authenticated;
grant execute on function private.admin_confirm_paymob_duplicate_refund(uuid,text,bigint,text) to authenticated;

create or replace function public.admin_list_paymob_duplicate_charge_alerts()
returns table (
  alert_id uuid, organization_id uuid, organization_name text, payment_order_id uuid,
  original_transaction_id text, duplicate_transaction_id text, provider_event_id text,
  amount_minor bigint, currency text, status text, detected_at timestamptz,
  resolved_at timestamptz, resolution_note text, provider_refund_transaction_id text,
  refund_amount_minor bigint, refund_confirmed_at timestamptz
)
language sql
security invoker
set search_path to 'pg_catalog', 'public', 'private', 'pg_temp'
as $function$
  select * from private.admin_list_paymob_duplicate_charge_alerts();
$function$;

create or replace function public.admin_review_paymob_duplicate_charge_alert(p_alert_id uuid,p_status text,p_note text)
returns uuid
language sql
security invoker
set search_path to 'pg_catalog', 'public', 'private', 'pg_temp'
as $function$
  select private.admin_review_paymob_duplicate_charge_alert(p_alert_id,p_status,p_note);
$function$;

create or replace function public.admin_confirm_paymob_duplicate_refund(p_alert_id uuid,p_refund_transaction_id text,p_refund_amount_minor bigint,p_note text)
returns uuid
language sql
security invoker
set search_path to 'pg_catalog', 'public', 'private', 'pg_temp'
as $function$
  select private.admin_confirm_paymob_duplicate_refund(p_alert_id,p_refund_transaction_id,p_refund_amount_minor,p_note);
$function$;

revoke all on function public.admin_list_paymob_duplicate_charge_alerts() from public, anon;
revoke all on function public.admin_review_paymob_duplicate_charge_alert(uuid,text,text) from public, anon;
revoke all on function public.admin_confirm_paymob_duplicate_refund(uuid,text,bigint,text) from public, anon;
grant execute on function public.admin_list_paymob_duplicate_charge_alerts() to authenticated;
grant execute on function public.admin_review_paymob_duplicate_charge_alert(uuid,text,text) to authenticated;
grant execute on function public.admin_confirm_paymob_duplicate_refund(uuid,text,bigint,text) to authenticated;

drop policy if exists paymob_duplicate_alerts_deny_client_access on public.paymob_duplicate_charge_alerts;
create policy paymob_duplicate_alerts_deny_client_access
  on public.paymob_duplicate_charge_alerts
  for all to anon, authenticated
  using (false) with check (false);
