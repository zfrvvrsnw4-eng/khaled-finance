begin;

alter table public.projects
  add column if not exists owner_capital_opening_amount numeric not null default 0,
  add column if not exists owner_capital_basis_description text;

create or replace function private.post_project_owner_capital_movement(
  p_project_id uuid,
  p_movement_type text,
  p_amount numeric,
  p_effective_date date,
  p_description text,
  p_request_id uuid,
  p_reversal_of_movement_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, private, pg_temp
as $$
declare
  v_org_id uuid;
  v_project public.projects%rowtype;
  v_existing public.project_owner_capital_movements%rowtype;
  v_source public.project_owner_capital_movements%rowtype;
  v_funds public.accounts%rowtype;
  v_equity public.accounts%rowtype;
  v_signed numeric;
  v_owner_balance numeric;
  v_funds_balance numeric;
  v_entry_id uuid;
  v_movement_id uuid;
  v_entry_date timestamptz;
  v_description text := nullif(btrim(p_description), '');
begin
  if auth.uid() is null then
    raise exception 'يجب تسجيل الدخول أولاً' using errcode = '42501';
  end if;
  if p_project_id is null or p_request_id is null or p_effective_date is null
     or p_amount is null or p_amount <= 0 then
    raise exception 'بيانات حركة رأس مال المالك غير مكتملة أو غير صحيحة';
  end if;

  v_org_id := private.require_financial_record_org('projects', p_project_id);
  if not private.has_financial_role(v_org_id, array['organization_owner','accountant']) then
    raise exception 'غير مسموح بتسجيل حركات رأس مال المالك' using errcode = '42501';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_org_id::text || ':' || p_request_id::text, 0));

  select * into v_existing
  from public.project_owner_capital_movements
  where organization_id = v_org_id and request_id = p_request_id;
  if found then
    if v_existing.project_id is distinct from p_project_id
       or v_existing.movement_type is distinct from p_movement_type
       or v_existing.amount is distinct from p_amount
       or v_existing.effective_date is distinct from p_effective_date
       or v_existing.description is distinct from v_description
       or v_existing.reversal_of_movement_id is distinct from p_reversal_of_movement_id
    then
      raise exception 'رقم الطلب مستخدم لحركة رأس مال مختلفة';
    end if;
    return v_existing.id;
  end if;

  select * into v_project
  from public.projects
  where id = p_project_id and organization_id = v_org_id
  for update;
  if not found or v_project.status <> 'active' then
    raise exception 'المشروع غير موجود أو غير نشط';
  end if;

  if p_movement_type not in ('opening_balance','contribution','withdrawal','reversal') then
    raise exception 'نوع حركة رأس المال غير مدعوم';
  end if;

  if p_movement_type = 'opening_balance' then
    if v_project.owner_capital_basis_confirmed then
      raise exception 'تم تأكيد رصيد رأس مال المالك الافتتاحي بالفعل';
    end if;
    if exists (
      select 1 from public.project_settlements s
      where s.project_id = p_project_id and s.status = 'approved'
    ) then
      raise exception 'لا يمكن تحديد رصيد افتتاحي بعد اعتماد تسويات؛ يلزم إجراء مطابقة تاريخية أولاً';
    end if;
    v_signed := p_amount;
  elsif p_movement_type = 'contribution' then
    if not v_project.owner_capital_basis_confirmed then
      raise exception 'يجب تأكيد أساس رأس مال المالك قبل تسجيل أي حركة';
    end if;
    v_signed := p_amount;
  elsif p_movement_type = 'withdrawal' then
    if not v_project.owner_capital_basis_confirmed then
      raise exception 'يجب تأكيد أساس رأس مال المالك قبل تسجيل أي حركة';
    end if;
    v_signed := -p_amount;
  else
    if p_reversal_of_movement_id is null then
      raise exception 'الحركة الأصلية المطلوبة للعكس غير محددة';
    end if;
    select * into v_source
    from public.project_owner_capital_movements
    where id = p_reversal_of_movement_id
      and organization_id = v_org_id
      and project_id = p_project_id
    for update;
    if not found or v_source.movement_type in ('opening_balance','reversal') then
      raise exception 'لا يمكن عكس هذه الحركة';
    end if;
    if v_source.amount <> p_amount or p_effective_date < v_source.effective_date then
      raise exception 'بيانات عكس الحركة غير مطابقة أو تاريخه يسبق الحركة الأصلية';
    end if;
    if exists (
      select 1 from public.project_owner_capital_movements r
      where r.organization_id = v_org_id
        and r.reversal_of_movement_id = v_source.id
    ) then
      raise exception 'تم عكس الحركة الأصلية من قبل';
    end if;
    v_signed := -v_source.signed_amount;
  end if;

  select * into v_funds
  from public.accounts
  where organization_id = v_org_id
    and project_id = p_project_id
    and account_type = 'project_funds'
    and is_active
  order by created_at, id
  limit 1
  for update;
  if not found then
    raise exception 'لا يوجد حساب أموال مشروع نشط؛ أنشئ حساب أموال المشروع أولاً';
  end if;

  select * into v_equity
  from public.accounts
  where organization_id = v_org_id
    and project_id = p_project_id
    and account_type = 'equity'
    and account_category = 'owner_capital'
  limit 1
  for update;

  if not found then
    insert into public.accounts (
      account_name, account_type, project_id, currency,
      opening_balance, is_active, account_category, organization_id
    )
    values (
      'رأس مال المالك - ' || v_project.project_name,
      'equity', p_project_id, 'EGP', 0, true, 'owner_capital', v_org_id
    )
    returning * into v_equity;
  end if;

  v_entry_date := (p_effective_date::timestamp at time zone 'Africa/Cairo');

  if v_signed < 0 then
    select coalesce(sum(m.signed_amount), 0)
    into v_owner_balance
    from public.project_owner_capital_movements m
    where m.organization_id = v_org_id
      and m.project_id = p_project_id
      and m.effective_date <= p_effective_date;
    if v_owner_balance < abs(v_signed) then
      raise exception 'رصيد رأس مال المالك غير كافٍ. المتاح: %، المطلوب: %',
        v_owner_balance, abs(v_signed);
    end if;

    select v_funds.opening_balance + coalesce(sum(jl.debit - jl.credit), 0)
    into v_funds_balance
    from public.journal_lines jl
    join public.journal_entries je
      on je.organization_id = jl.organization_id
     and je.id = jl.journal_entry_id
    where jl.organization_id = v_org_id
      and jl.account_id = v_funds.id
      and je.status = 'posted'
      and je.entry_date < ((p_effective_date + 1)::timestamp at time zone 'Africa/Cairo');
    if v_funds_balance < abs(v_signed) then
      raise exception 'رصيد أموال المشروع غير كافٍ. المتاح: %، المطلوب: %',
        v_funds_balance, abs(v_signed);
    end if;
  end if;

  insert into public.journal_entries (entry_date, description, status, transaction_id, organization_id)
  values (
    v_entry_date,
    coalesce(v_description, 'حركة رأس مال المالك'),
    'draft',
    null,
    v_org_id
  )
  returning id into v_entry_id;

  if v_signed > 0 then
    insert into public.journal_lines (
      journal_entry_id, account_id, debit, credit, description, organization_id
    ) values
      (v_entry_id, v_funds.id, abs(v_signed), 0, coalesce(v_description, 'إضافة رأس مال المالك'), v_org_id),
      (v_entry_id, v_equity.id, 0, abs(v_signed), coalesce(v_description, 'إضافة رأس مال المالك'), v_org_id);
  else
    insert into public.journal_lines (
      journal_entry_id, account_id, debit, credit, description, organization_id
    ) values
      (v_entry_id, v_equity.id, abs(v_signed), 0, coalesce(v_description, 'سحب من رأس مال المالك'), v_org_id),
      (v_entry_id, v_funds.id, 0, abs(v_signed), coalesce(v_description, 'سحب من رأس مال المالك'), v_org_id);
  end if;

  update public.journal_entries
  set status = 'posted'
  where id = v_entry_id and organization_id = v_org_id and status = 'draft';
  if not found then
    raise exception 'فشل ترحيل قيد رأس مال المالك';
  end if;

  insert into public.project_owner_capital_movements (
    organization_id, project_id, movement_type, amount, signed_amount,
    effective_date, description, request_id, reversal_of_movement_id,
    journal_entry_id, created_by
  ) values (
    v_org_id, p_project_id, p_movement_type, p_amount, v_signed,
    p_effective_date, v_description, p_request_id,
    p_reversal_of_movement_id, v_entry_id, auth.uid()
  )
  returning id into v_movement_id;

  if p_movement_type = 'opening_balance' then
    update public.projects
    set owner_capital_basis_confirmed = true,
        owner_capital_basis_confirmed_at = now(),
        owner_capital_basis_confirmed_by = auth.uid(),
        owner_capital_basis_effective_date = p_effective_date,
        owner_capital_basis_request_id = p_request_id,
        owner_capital_opening_amount = p_amount,
        owner_capital_basis_description = v_description
    where id = p_project_id and organization_id = v_org_id;
  end if;

  return v_movement_id;
end;
$$;

create or replace function private.confirm_project_owner_capital_basis(
  p_project_id uuid,
  p_opening_amount numeric,
  p_effective_date date,
  p_description text,
  p_request_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, private, pg_temp
as $$
declare
  v_org_id uuid;
  v_project public.projects%rowtype;
  v_existing public.project_owner_capital_movements%rowtype;
  v_description text := nullif(btrim(p_description), '');
begin
  if auth.uid() is null then
    raise exception 'يجب تسجيل الدخول أولاً' using errcode = '42501';
  end if;
  if p_opening_amount is null or p_opening_amount < 0
     or p_effective_date is null or p_request_id is null then
    raise exception 'بيانات رصيد رأس المال الافتتاحي غير صحيحة';
  end if;
  v_org_id := private.require_financial_record_org('projects', p_project_id);
  if not private.has_financial_role(v_org_id, array['organization_owner','accountant']) then
    raise exception 'غير مسموح بتأكيد رصيد رأس مال المالك' using errcode = '42501';
  end if;
  select * into v_project from public.projects
  where id = p_project_id and organization_id = v_org_id for update;
  if not found then raise exception 'المشروع غير موجود'; end if;

  if v_project.owner_capital_basis_confirmed then
    if v_project.owner_capital_basis_request_id = p_request_id
       and v_project.owner_capital_basis_effective_date = p_effective_date
       and v_project.owner_capital_opening_amount = p_opening_amount
       and v_project.owner_capital_basis_description is not distinct from v_description then
      select * into v_existing from public.project_owner_capital_movements
      where organization_id = v_org_id and request_id = p_request_id;
      return v_existing.id;
    end if;
    raise exception 'تم تأكيد أساس رأس مال المالك بالفعل ببيانات مختلفة';
  end if;

  if p_opening_amount > 0 then
    return private.post_project_owner_capital_movement(
      p_project_id, 'opening_balance', p_opening_amount, p_effective_date,
      p_description, p_request_id, null
    );
  end if;

  if exists (
    select 1 from public.project_settlements s
    where s.project_id = p_project_id and s.status = 'approved'
  ) then
    raise exception 'لا يمكن تأكيد رصيد افتتاحي بعد اعتماد تسويات؛ يلزم إجراء مطابقة تاريخية أولاً';
  end if;

  update public.projects
  set owner_capital_basis_confirmed = true,
      owner_capital_basis_confirmed_at = now(),
      owner_capital_basis_confirmed_by = auth.uid(),
      owner_capital_basis_effective_date = p_effective_date,
      owner_capital_basis_request_id = p_request_id,
      owner_capital_opening_amount = 0,
      owner_capital_basis_description = v_description
  where id = p_project_id and organization_id = v_org_id;
  return null;
end;
$$;

commit;
