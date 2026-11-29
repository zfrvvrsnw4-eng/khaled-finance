begin;

create or replace function private.enforce_investment_module_feature()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_enabled boolean;
begin
  select coalesce((sp.features->>'investments')::boolean, false)
    into v_enabled
  from public.projects p
  join public.subscriptions s on s.organization_id = p.organization_id
  join public.subscription_plans sp on sp.id = s.plan_id
  where p.id = new.project_id
    and (
      (s.status = 'trialing' and s.trial_ends_at > now()) or
      (s.status = 'active' and s.current_period_end > now()) or
      (s.status = 'past_due' and s.current_period_end > now() - interval '7 days')
    )
  order by s.created_at desc, s.id desc
  limit 1;

  if coalesce(v_enabled, false) is not true then
    raise exception 'Your subscription plan does not include investment management' using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_investment_module_feature on public.agreements;
create trigger enforce_investment_module_feature
before insert or update of project_id on public.agreements
for each row execute function private.enforce_investment_module_feature();

drop trigger if exists enforce_investment_module_feature on public.project_settlements;
create trigger enforce_investment_module_feature
before insert or update of project_id on public.project_settlements
for each row execute function private.enforce_investment_module_feature();

create or replace function private.enforce_real_estate_feature_for_record()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_project_id uuid;
  v_org_id uuid;
  v_project_type text;
  v_enabled boolean;
begin
  case tg_table_name
    when 'project_units' then
      v_project_id := new.project_id;
    when 'unit_sales', 'unit_reservations' then
      select project_id into v_project_id from public.project_units where id = new.unit_id;
    when 'unit_installments', 'unit_sale_receipts' then
      select pu.project_id into v_project_id
      from public.unit_sales us join public.project_units pu on pu.id = us.unit_id
      where us.id = new.sale_id;
    when 'unit_installment_allocations' then
      select pu.project_id into v_project_id
      from public.unit_installments ui
      join public.unit_sales us on us.id = ui.sale_id
      join public.project_units pu on pu.id = us.unit_id
      where ui.id = new.installment_id;
    when 'unit_reservation_deposits' then
      select pu.project_id into v_project_id
      from public.unit_reservations ur join public.project_units pu on pu.id = ur.unit_id
      where ur.id = new.reservation_id;
    when 'unit_reservation_deposit_refunds', 'unit_reservation_deposit_applications' then
      select pu.project_id into v_project_id
      from public.unit_reservation_deposits d
      join public.unit_reservations ur on ur.id = d.reservation_id
      join public.project_units pu on pu.id = ur.unit_id
      where d.id = new.deposit_id;
    else
      raise exception 'Unsupported real-estate entitlement table: %', tg_table_name using errcode = '22023';
  end case;

  select organization_id, project_type into v_org_id, v_project_type
  from public.projects where id = v_project_id;
  if v_org_id is null or v_project_type <> 'real_estate' then
    raise exception 'A valid real-estate project is required for this operation' using errcode = '23514';
  end if;

  select coalesce((sp.features->>'real_estate')::boolean, false) into v_enabled
  from public.subscriptions s
  join public.subscription_plans sp on sp.id = s.plan_id
  where s.organization_id = v_org_id
    and (
      (s.status = 'trialing' and s.trial_ends_at > now()) or
      (s.status = 'active' and s.current_period_end > now()) or
      (s.status = 'past_due' and s.current_period_end > now() - interval '7 days')
    )
  order by s.created_at desc, s.id desc
  limit 1;

  if coalesce(v_enabled, false) is not true then
    raise exception 'Your subscription plan does not include real-estate management' using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists zz_enforce_real_estate_feature on public.project_units;
create trigger zz_enforce_real_estate_feature
before insert or update of project_id on public.project_units
for each row execute function private.enforce_real_estate_feature_for_record();

drop trigger if exists zz_enforce_real_estate_feature on public.unit_sales;
create trigger zz_enforce_real_estate_feature
before insert or update of unit_id on public.unit_sales
for each row execute function private.enforce_real_estate_feature_for_record();

drop trigger if exists zz_enforce_real_estate_feature on public.unit_reservations;
create trigger zz_enforce_real_estate_feature
before insert or update of unit_id on public.unit_reservations
for each row execute function private.enforce_real_estate_feature_for_record();

drop trigger if exists zz_enforce_real_estate_feature on public.unit_installments;
create trigger zz_enforce_real_estate_feature
before insert or update of sale_id on public.unit_installments
for each row execute function private.enforce_real_estate_feature_for_record();

drop trigger if exists zz_enforce_real_estate_feature on public.unit_sale_receipts;
create trigger zz_enforce_real_estate_feature
before insert or update of sale_id on public.unit_sale_receipts
for each row execute function private.enforce_real_estate_feature_for_record();

drop trigger if exists zz_enforce_real_estate_feature on public.unit_installment_allocations;
create trigger zz_enforce_real_estate_feature
before insert or update of installment_id on public.unit_installment_allocations
for each row execute function private.enforce_real_estate_feature_for_record();

drop trigger if exists zz_enforce_real_estate_feature on public.unit_reservation_deposits;
create trigger zz_enforce_real_estate_feature
before insert or update of reservation_id on public.unit_reservation_deposits
for each row execute function private.enforce_real_estate_feature_for_record();

drop trigger if exists zz_enforce_real_estate_feature on public.unit_reservation_deposit_refunds;
create trigger zz_enforce_real_estate_feature
before insert or update of deposit_id on public.unit_reservation_deposit_refunds
for each row execute function private.enforce_real_estate_feature_for_record();

drop trigger if exists zz_enforce_real_estate_feature on public.unit_reservation_deposit_applications;
create trigger zz_enforce_real_estate_feature
before insert or update of deposit_id on public.unit_reservation_deposit_applications
for each row execute function private.enforce_real_estate_feature_for_record();

revoke all on function private.enforce_investment_module_feature() from public, anon, authenticated;
revoke all on function private.enforce_real_estate_feature_for_record() from public, anon, authenticated;

commit;