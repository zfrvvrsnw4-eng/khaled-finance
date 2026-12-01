begin;

alter table public.settlement_allocations
  drop constraint if exists settlement_allocations_party_type_check,
  drop constraint if exists settlement_allocations_check;
alter table public.settlement_allocations
  add constraint settlement_allocations_party_type_check
    check (party_type = any (array['owner','owner_capital','investor'])),
  add constraint settlement_allocations_check
    check (
      ((party_type in ('owner','owner_capital')) and person_id is null)
      or (party_type = 'investor' and person_id is not null)
    );

alter table public.party_loss_ledger
  drop constraint if exists party_loss_ledger_party_type_check,
  drop constraint if exists party_loss_ledger_check;
alter table public.party_loss_ledger
  add constraint party_loss_ledger_party_type_check
    check (party_type = any (array['owner','owner_capital','investor'])),
  add constraint party_loss_ledger_check
    check (
      ((party_type in ('owner','owner_capital')) and person_id is null)
      or (party_type = 'investor' and person_id is not null)
    );

create unique index if not exists settlement_allocations_one_owner_row_per_type_uidx
  on public.settlement_allocations(settlement_id, party_type)
  where party_type in ('owner','owner_capital');

create table if not exists public.settlement_owner_capital_snapshots (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  settlement_id uuid not null,
  project_id uuid not null,
  cutoff_date date not null,
  owner_capital_amount numeric not null check (owner_capital_amount >= 0),
  investor_capital_total numeric not null check (investor_capital_total >= 0),
  owner_participation_pct numeric not null check (owner_participation_pct between 0 and 100),
  investor_pool_pct numeric not null check (investor_pool_pct between 0 and 100),
  profit_distribution_method text not null,
  loss_distribution_method text not null,
  created_at timestamptz not null default now(),
  constraint settlement_owner_capital_snapshots_org_id_key unique (organization_id,id),
  constraint settlement_owner_capital_snapshots_settlement_key unique (organization_id,settlement_id),
  constraint settlement_owner_capital_snapshots_settlement_fkey
    foreign key (organization_id,settlement_id)
    references public.project_settlements(organization_id,id) on delete restrict,
  constraint settlement_owner_capital_snapshots_project_fkey
    foreign key (organization_id,project_id)
    references public.projects(organization_id,id) on delete restrict
);

create index if not exists settlement_owner_capital_snapshots_project_date_idx
  on public.settlement_owner_capital_snapshots(organization_id,project_id,cutoff_date);

alter table public.settlement_owner_capital_snapshots enable row level security;
drop policy if exists settlement_owner_capital_snapshots_tenant_read on public.settlement_owner_capital_snapshots;
create policy settlement_owner_capital_snapshots_tenant_read
on public.settlement_owner_capital_snapshots
for select to authenticated
using (
  organization_id = (select private.current_organization_id())
  and (select private.has_active_financial_access(settlement_owner_capital_snapshots.organization_id))
);
revoke all on table public.settlement_owner_capital_snapshots from anon,authenticated;
grant select on table public.settlement_owner_capital_snapshots to authenticated;

create or replace function public.prevent_approved_owner_capital_snapshot_mutation()
returns trigger
language plpgsql
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_settlement_id uuid;
  v_status text;
begin
  v_settlement_id := case when TG_OP = 'DELETE' then OLD.settlement_id else NEW.settlement_id end;
  select status into v_status from public.project_settlements where id = v_settlement_id;
  if v_status = 'approved' then
    raise exception 'Approved owner capital snapshots are immutable';
  end if;
  if TG_OP = 'DELETE' then return OLD; end if;
  return NEW;
end;
$$;

drop trigger if exists settlement_owner_capital_snapshots_immutable on public.settlement_owner_capital_snapshots;
create trigger settlement_owner_capital_snapshots_immutable
before update or delete on public.settlement_owner_capital_snapshots
for each row execute function public.prevent_approved_owner_capital_snapshot_mutation();
revoke all on function public.prevent_approved_owner_capital_snapshot_mutation() from public,anon,authenticated;

create or replace function private.prepare_project_settlement_v2(p_settlement_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $function$
declare
  v_settlement record;
  v_project record;
  v_agreement record;

  v_revenue numeric := 0;
  v_expenses numeric := 0;
  v_net_result numeric := 0;

  v_agreement_count integer := 0;
  v_total_capital numeric := 0;
  v_owner_capital numeric := 0;
  v_owner_participation_pct numeric := 0;
  v_investor_pool_pct numeric := 100;
  v_profit_pct_sum numeric := 0;
  v_loss_pct_sum numeric := 0;

  v_profit_weight numeric;
  v_loss_weight numeric;
  v_profit_pct numeric;
  v_loss_pct numeric;
  v_profit_pool_total numeric := 0;
  v_loss_pool_total numeric := 0;
  v_profit_pool_remaining numeric := 0;
  v_loss_pool_remaining numeric := 0;
  v_agreement_index integer := 0;

  v_opening_loss numeric;
  v_profit_base numeric;
  v_recovered numeric;
  v_baba_cut numeric;
  v_current_loss numeric;
  v_closing_loss numeric;
  v_net_profit numeric;

  v_baba_gross_profit numeric := 0;

  v_owner_opening_loss numeric := 0;
  v_owner_profit_base numeric := 0;
  v_owner_recovered numeric := 0;
  v_owner_current_loss numeric := 0;
  v_owner_closing_loss numeric := 0;
  v_owner_net_profit numeric := 0;
begin
  perform private.require_financial_record_org('project_settlements', p_settlement_id);
  if auth.uid() is null then
    raise exception 'يجب تسجيل الدخول أولاً';
  end if;

  if coalesce(private.current_organization_membership_role(), '') not in ('organization_owner','accountant') then
    raise exception 'غير مسموح بتجهيز التسوية';
  end if;

  select * into v_settlement
  from public.project_settlements
  where id = p_settlement_id
  for update;
  if not found then raise exception 'التسوية غير موجودة'; end if;
  if v_settlement.status <> 'draft' then raise exception 'يمكن تجهيز المسودات فقط'; end if;
  if not public.can_prepare_settlement(p_settlement_id) then
    raise exception 'لا يمكن إعادة تجهيز هذه التسوية لوجود حركات خسائر أو مدفوعات مرتبطة بها';
  end if;

  select * into v_project
  from public.projects
  where id = v_settlement.project_id;
  if not found then raise exception 'المشروع غير موجود'; end if;
  if not v_project.owner_capital_basis_confirmed then
    raise exception 'يجب تأكيد رصيد رأس مال المالك الافتتاحي قبل تجهيز التسوية';
  end if;

  if v_settlement.period_start is null
     or v_settlement.period_end is null
     or v_settlement.period_end < v_settlement.period_start then
    raise exception 'فترة التسوية غير صحيحة';
  end if;

  if exists (
    select 1 from public.project_settlements s
    where s.project_id = v_settlement.project_id
      and s.id <> p_settlement_id
      and s.status in ('draft','approved')
      and s.period_start <= v_settlement.period_end
      and s.period_end >= v_settlement.period_start
  ) then
    raise exception 'فترة التسوية تتداخل مع تسوية أخرى مسودة أو معتمدة';
  end if;

  select
    count(*),
    coalesce(sum(a.capital_amount),0),
    coalesce(sum(a.investor_profit_allocation_pct),0),
    coalesce(sum(a.investor_loss_allocation_pct),0)
  into v_agreement_count,v_total_capital,v_profit_pct_sum,v_loss_pct_sum
  from public.agreements a
  where a.project_id = v_settlement.project_id
    and a.valid_from <= v_settlement.period_start
    and (a.valid_to is null or a.valid_to >= v_settlement.period_end)
    and (not a.is_terminated or a.valid_to is not null);

  if v_agreement_count = 0 then
    raise exception 'لا توجد اتفاقات سارية طوال فترة التسوية';
  end if;
  if v_total_capital <= 0 then
    raise exception 'إجمالي رأس مال المستثمرين يجب أن يكون أكبر من صفر';
  end if;

  if exists (
    select 1 from public.agreements a
    where a.project_id = v_settlement.project_id
      and a.valid_from <= v_settlement.period_start
      and (a.valid_to is null or a.valid_to >= v_settlement.period_end)
      and (not a.is_terminated or a.valid_to is not null)
    group by a.person_id
    having count(*) > 1
  ) then
    raise exception 'يوجد أكثر من اتفاق سارٍ لنفس المستثمر';
  end if;

  if v_project.profit_distribution_method = 'agreement' and v_profit_pct_sum <= 0 then
    raise exception 'مجموع نسب توزيع أرباح المستثمرين يجب أن يكون أكبر من صفر';
  end if;
  if v_project.loss_distribution_method = 'agreement' and v_loss_pct_sum <= 0 then
    raise exception 'مجموع نسب توزيع خسائر المستثمرين يجب أن يكون أكبر من صفر';
  end if;

  select coalesce(sum(m.signed_amount),0)
  into v_owner_capital
  from public.project_owner_capital_movements m
  where m.organization_id = v_project.organization_id
    and m.project_id = v_settlement.project_id
    and m.effective_date <= v_settlement.period_end;
  if v_owner_capital < 0 then
    raise exception 'رصيد رأس مال المالك لا يمكن أن يكون سالبًا عند تاريخ التسوية';
  end if;

  v_owner_participation_pct :=
    case when v_owner_capital + v_total_capital = 0 then 0
    else v_owner_capital / (v_owner_capital + v_total_capital) * 100 end;
  v_investor_pool_pct := 100 - v_owner_participation_pct;

  select total_revenue,total_expenses,net_result
  into v_revenue,v_expenses,v_net_result
  from public.get_project_financial_result(
    v_settlement.project_id,
    v_settlement.period_start,
    v_settlement.period_end
  );

  update public.project_settlements
  set total_project_profit = greatest(v_net_result,0),
      total_project_loss = greatest(-v_net_result,0)
  where id = p_settlement_id;

  delete from public.settlement_allocations where settlement_id = p_settlement_id;
  delete from public.settlement_agreement_snapshots where settlement_id = p_settlement_id;
  delete from public.settlement_owner_capital_snapshots where settlement_id = p_settlement_id;

  insert into public.settlement_owner_capital_snapshots (
    organization_id,settlement_id,project_id,cutoff_date,
    owner_capital_amount,investor_capital_total,owner_participation_pct,
    investor_pool_pct,profit_distribution_method,loss_distribution_method
  ) values (
    v_project.organization_id,p_settlement_id,v_settlement.project_id,v_settlement.period_end,
    v_owner_capital,v_total_capital,v_owner_participation_pct,v_investor_pool_pct,
    v_project.profit_distribution_method,v_project.loss_distribution_method
  );

  v_profit_pool_total :=
    greatest(v_net_result,0) - round(greatest(v_net_result,0) * v_owner_participation_pct / 100,2);
  v_loss_pool_total :=
    greatest(-v_net_result,0) - round(greatest(-v_net_result,0) * v_owner_participation_pct / 100,2);
  v_profit_pool_remaining := v_profit_pool_total;
  v_loss_pool_remaining := v_loss_pool_total;

  for v_agreement in
    select a.*
    from public.agreements a
    where a.project_id = v_settlement.project_id
      and a.valid_from <= v_settlement.period_start
      and (a.valid_to is null or a.valid_to >= v_settlement.period_end)
      and (not a.is_terminated or a.valid_to is not null)
    order by a.person_id
  loop
    v_agreement_index := v_agreement_index + 1;

    if v_project.profit_distribution_method = 'capital' then
      v_profit_weight := v_agreement.capital_amount / v_total_capital;
    else
      v_profit_weight := coalesce(v_agreement.investor_profit_allocation_pct,0) / v_profit_pct_sum;
    end if;

    if v_project.loss_distribution_method = 'capital' then
      v_loss_weight := v_agreement.capital_amount / v_total_capital;
    else
      v_loss_weight := coalesce(v_agreement.investor_loss_allocation_pct,0) / v_loss_pct_sum;
    end if;

    v_profit_pct := v_investor_pool_pct * v_profit_weight;
    v_loss_pct := v_investor_pool_pct * v_loss_weight;

    if v_agreement_index = v_agreement_count then
      v_profit_base := v_profit_pool_remaining;
      v_current_loss := v_loss_pool_remaining;
    else
      v_profit_base := round(v_profit_pool_total * v_profit_weight,2);
      v_current_loss := round(v_loss_pool_total * v_loss_weight,2);
      v_profit_pool_remaining := v_profit_pool_remaining - v_profit_base;
      v_loss_pool_remaining := v_loss_pool_remaining - v_current_loss;
    end if;

    insert into public.settlement_agreement_snapshots (
      settlement_id,person_id,original_agreement_id,capital_amount,
      investor_profit_allocation_pct,investor_loss_allocation_pct,baba_profit_cut_pct
    ) values (
      p_settlement_id,v_agreement.person_id,v_agreement.id,v_agreement.capital_amount,
      v_profit_pct,v_loss_pct,v_agreement.baba_profit_cut_pct
    );

    v_opening_loss := public.get_party_opening_loss(
      v_settlement.project_id,'investor',v_agreement.person_id,v_settlement.period_start
    );
    v_recovered := least(v_profit_base,v_opening_loss);
    v_baba_cut := round((v_profit_base-v_recovered) * v_agreement.baba_profit_cut_pct / 100,2);
    v_net_profit := v_profit_base-v_recovered-v_baba_cut;
    v_closing_loss := v_opening_loss-v_recovered+v_current_loss;

    insert into public.settlement_allocations (
      settlement_id,party_type,person_id,profit_base_share,baba_profit_cut,
      net_profit_entitlement,opening_loss_balance,current_loss_share,
      loss_recovered_from_profit,closing_loss_balance,net_payable
    ) values (
      p_settlement_id,'investor',v_agreement.person_id,v_profit_base,v_baba_cut,
      v_net_profit,v_opening_loss,v_current_loss,v_recovered,v_closing_loss,v_net_profit
    );

    v_baba_gross_profit := v_baba_gross_profit + v_baba_cut;
  end loop;

  v_owner_opening_loss := public.get_party_opening_loss(
    v_settlement.project_id,'owner_capital',null,v_settlement.period_start
  );
  v_owner_profit_base := round(greatest(v_net_result,0) * v_owner_participation_pct / 100,2);
  v_owner_current_loss := round(greatest(-v_net_result,0) * v_owner_participation_pct / 100,2);
  v_owner_recovered := least(v_owner_profit_base,v_owner_opening_loss);
  v_owner_net_profit := v_owner_profit_base-v_owner_recovered;
  v_owner_closing_loss := v_owner_opening_loss-v_owner_recovered+v_owner_current_loss;

  if v_owner_capital > 0 or v_owner_opening_loss > 0 or v_owner_profit_base > 0 or v_owner_current_loss > 0 then
    insert into public.settlement_allocations (
      settlement_id,party_type,person_id,profit_base_share,baba_profit_cut,
      net_profit_entitlement,opening_loss_balance,current_loss_share,
      loss_recovered_from_profit,closing_loss_balance,net_payable
    ) values (
      p_settlement_id,'owner_capital',null,v_owner_profit_base,0,
      v_owner_net_profit,v_owner_opening_loss,v_owner_current_loss,
      v_owner_recovered,v_owner_closing_loss,v_owner_net_profit
    );
  end if;

  if v_baba_gross_profit > 0 then
    insert into public.settlement_allocations (
      settlement_id,party_type,person_id,profit_base_share,baba_profit_cut,
      net_profit_entitlement,opening_loss_balance,current_loss_share,
      loss_recovered_from_profit,closing_loss_balance,net_payable
    ) values (
      p_settlement_id,'owner',null,v_baba_gross_profit,0,
      v_baba_gross_profit,0,0,0,0,v_baba_gross_profit
    );
  end if;
end;
$function$;

commit;
