-- Regression test: refunded sale receipts must stop counting as paid installments.
-- Safe to run in a tenant-enabled test environment; all records are rolled back.
begin;

do $setup$
declare
  v_org uuid;
  v_user uuid;
begin
  select m.organization_id, m.user_id
    into v_org, v_user
  from public.organization_members m
  join public.organizations o on o.id = m.organization_id
  join public.subscriptions s on s.organization_id = m.organization_id
  join public.subscription_plans p on p.id = s.plan_id
  where m.role = 'organization_owner'
    and m.status = 'active'
    and o.status = 'active'
    and s.status in ('active','trialing')
    and coalesce(s.current_period_end, s.trial_ends_at) > now()
    and p.active = true
    and coalesce((p.features->>'real_estate')::boolean, false)
  order by m.created_at
  limit 1;

  if v_org is null or v_user is null then
    raise exception 'An active organization owner is required for this test';
  end if;

  perform set_config('request.jwt.claim.sub', v_user::text, true);
  perform set_config(
    'request.jwt.claims',
    jsonb_build_object('sub', v_user::text, 'role', 'authenticated')::text,
    true
  );
  perform set_config(
    'request.headers',
    jsonb_build_object('x-organization-id', v_org::text)::text,
    true
  );
end
$setup$;

set local role authenticated;

do $test$
declare
  v_project uuid;
  v_revenue uuid;
  v_cash uuid;
  v_unit uuid;
  v_sale uuid;
  v_receipt uuid;
  v_installment_count integer;
  v_paid numeric(18,2);
  v_remaining numeric(18,2);
begin
  insert into public.projects(project_name, project_type)
  values ('QA installment refund ' || gen_random_uuid()::text, 'real_estate')
  returning id into v_project;

  v_revenue := public.create_account_with_opening_balance(
    'إيرادات اختبار استرداد الأقساط', 'revenue', v_project, null, 'EGP', 0, 'revenue'
  );
  v_cash := public.create_account_with_opening_balance(
    'خزينة اختبار استرداد الأقساط', 'cash', null, null, 'EGP', 0, 'cash'
  );

  insert into public.project_units(project_id, unit_code, unit_type, area_m2)
  values (v_project, 'QA-' || left(gen_random_uuid()::text, 12), 'apartment', 100)
  returning id into v_unit;

  insert into public.unit_sales(unit_id, buyer_name, contract_date, sale_price)
  values (v_unit, 'QA Refund Buyer', current_date, 1000)
  returning id into v_sale;

  v_installment_count := public.create_unit_installment_schedule(v_sale, 2, current_date + 30);
  if v_installment_count <> 2 then
    raise exception 'Expected 2 installments, got %', v_installment_count;
  end if;

  v_receipt := public.record_unit_sale_receipt(
    v_sale, v_cash, 200, now(), 'QA-REFUND-' || gen_random_uuid()::text,
    'Regression test receipt', gen_random_uuid()
  );

  perform public.record_unit_sale_refund(
    v_receipt, now(), 'Regression test refund', gen_random_uuid()
  );

  select coalesce(sum(paid_amount), 0), coalesce(sum(remaining_amount), 0)
    into v_paid, v_remaining
  from public.unit_installment_balances
  where sale_id = v_sale;

  if v_paid <> 0 or v_remaining <> 1000 then
    raise exception 'Refunded receipt still affects installments: paid %, remaining %',
      v_paid, v_remaining;
  end if;

  if not exists (
    select 1 from public.unit_sale_receipts
    where id = v_receipt and status = 'reversed'
  ) then
    raise exception 'Refund did not mark the original receipt as reversed';
  end if;
end
$test$;

rollback;
