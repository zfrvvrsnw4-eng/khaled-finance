begin;

alter table public.projects
  add column if not exists owner_capital_basis_confirmed boolean not null default false,
  add column if not exists owner_capital_basis_confirmed_at timestamptz,
  add column if not exists owner_capital_basis_confirmed_by uuid,
  add column if not exists owner_capital_basis_effective_date date,
  add column if not exists owner_capital_basis_request_id uuid;

create unique index if not exists projects_owner_capital_basis_request_uidx
  on public.projects (organization_id, owner_capital_basis_request_id)
  where owner_capital_basis_request_id is not null;

create table if not exists public.project_owner_capital_movements (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  project_id uuid not null,
  movement_type text not null check (movement_type in ('opening_balance','contribution','withdrawal','reversal')),
  amount numeric not null check (amount > 0),
  signed_amount numeric not null check (signed_amount <> 0),
  effective_date date not null,
  description text,
  request_id uuid not null,
  reversal_of_movement_id uuid,
  journal_entry_id uuid not null,
  created_by uuid not null,
  created_at timestamptz not null default now(),
  posted_at timestamptz not null default now(),
  constraint project_owner_capital_movements_project_fkey
    foreign key (organization_id, project_id)
    references public.projects(organization_id, id) on delete restrict,
  constraint project_owner_capital_movements_journal_fkey
    foreign key (organization_id, journal_entry_id)
    references public.journal_entries(organization_id, id) on delete restrict,
  constraint project_owner_capital_movements_reversal_fkey
    foreign key (organization_id, reversal_of_movement_id)
    references public.project_owner_capital_movements(organization_id, id) on delete restrict,
  constraint project_owner_capital_movements_request_key
    unique (organization_id, request_id),
  constraint project_owner_capital_movements_org_id_key
    unique (organization_id, id),
  constraint project_owner_capital_movements_journal_key
    unique (journal_entry_id),
  constraint project_owner_capital_movements_sign_check
    check (
      (movement_type in ('opening_balance','contribution') and signed_amount = amount)
      or (movement_type = 'withdrawal' and signed_amount = -amount)
      or movement_type = 'reversal'
    ),
  constraint project_owner_capital_movements_reversal_type_check
    check ((movement_type = 'reversal' and reversal_of_movement_id is not null)
      or (movement_type <> 'reversal' and reversal_of_movement_id is null))
);

create unique index if not exists project_owner_capital_movements_one_reversal_uidx
  on public.project_owner_capital_movements (organization_id, reversal_of_movement_id)
  where reversal_of_movement_id is not null;

create index if not exists project_owner_capital_movements_project_date_idx
  on public.project_owner_capital_movements (organization_id, project_id, effective_date, created_at);

create unique index if not exists accounts_one_owner_capital_equity_per_project_uidx
  on public.accounts (organization_id, project_id)
  where account_type = 'equity' and account_category = 'owner_capital' and project_id is not null;

alter table public.project_owner_capital_movements enable row level security;

drop policy if exists project_owner_capital_movements_tenant_read on public.project_owner_capital_movements;
create policy project_owner_capital_movements_tenant_read
on public.project_owner_capital_movements
for select to authenticated
using (
  organization_id = (select private.current_organization_id())
  and (select private.has_active_financial_access(project_owner_capital_movements.organization_id))
);

revoke all on table public.project_owner_capital_movements from anon, authenticated;
grant select on table public.project_owner_capital_movements to authenticated;

create or replace function public.prevent_project_owner_capital_movement_mutation()
returns trigger
language plpgsql
set search_path = pg_catalog, public, pg_temp
as $$
begin
  raise exception 'Posted owner capital movements are immutable; create a reversal instead';
end;
$$;

drop trigger if exists project_owner_capital_movements_immutable on public.project_owner_capital_movements;
create trigger project_owner_capital_movements_immutable
before update or delete on public.project_owner_capital_movements
for each row execute function public.prevent_project_owner_capital_movement_mutation();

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

    v_entry_date := (p_effective_date::timestamp at time zone 'Africa/Cairo');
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
  else
    v_entry_date := (p_effective_date::timestamp at time zone 'Africa/Cairo');
  end if;

  insert into public.journal_entries (entry_date, description, status, transaction_id, organization_id)
  values (
    v_entry_date,
    coalesce(nullif(btrim(p_description), ''), 'حركة رأس مال المالك'),
    'draft',
    null,
    v_org_id
  )
  returning id into v_entry_id;

  if v_signed > 0 then
    insert into public.journal_lines (
      journal_entry_id, account_id, debit, credit, description, organization_id
    ) values
      (v_entry_id, v_funds.id, abs(v_signed), 0, coalesce(p_description, 'إضافة رأس مال المالك'), v_org_id),
      (v_entry_id, v_equity.id, 0, abs(v_signed), coalesce(p_description, 'إضافة رأس مال المالك'), v_org_id);
  else
    insert into public.journal_lines (
      journal_entry_id, account_id, debit, credit, description, organization_id
    ) values
      (v_entry_id, v_equity.id, abs(v_signed), 0, coalesce(p_description, 'سحب من رأس مال المالك'), v_org_id),
      (v_entry_id, v_funds.id, 0, abs(v_signed), coalesce(p_description, 'سحب من رأس مال المالك'), v_org_id);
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
    p_effective_date, nullif(btrim(p_description), ''), p_request_id,
    p_reversal_of_movement_id, v_entry_id, auth.uid()
  )
  returning id into v_movement_id;

  if p_movement_type = 'opening_balance' then
    update public.projects
    set owner_capital_basis_confirmed = true,
        owner_capital_basis_confirmed_at = now(),
        owner_capital_basis_confirmed_by = auth.uid(),
        owner_capital_basis_effective_date = p_effective_date,
        owner_capital_basis_request_id = p_request_id
    where id = p_project_id and organization_id = v_org_id;
  end if;

  return v_movement_id;
end;
$$;

create or replace function private.reverse_project_owner_capital_movement(
  p_movement_id uuid,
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
  v_source public.project_owner_capital_movements%rowtype;
begin
  if auth.uid() is null then
    raise exception 'يجب تسجيل الدخول أولاً' using errcode = '42501';
  end if;
  select * into v_source
  from public.project_owner_capital_movements
  where id = p_movement_id
    and organization_id = private.current_organization_id();
  if not found then
    raise exception 'حركة رأس المال غير موجودة';
  end if;
  return private.post_project_owner_capital_movement(
    v_source.project_id, 'reversal', v_source.amount, p_effective_date,
    p_description, p_request_id, v_source.id
  );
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
       and v_project.owner_capital_basis_effective_date = p_effective_date then
      select * into v_existing from public.project_owner_capital_movements
      where organization_id = v_org_id and request_id = p_request_id;
      return v_existing.id;
    end if;
    raise exception 'تم تأكيد أساس رأس مال المالك بالفعل';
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
      owner_capital_basis_request_id = p_request_id
  where id = p_project_id and organization_id = v_org_id;
  return null;
end;
$$;

create or replace function public.confirm_project_owner_capital_basis(
  p_project_id uuid,
  p_opening_amount numeric,
  p_effective_date date,
  p_description text,
  p_request_id uuid
)
returns uuid
language sql
security invoker
set search_path = public, private, pg_temp
as $$ select private.confirm_project_owner_capital_basis(
  p_project_id, p_opening_amount, p_effective_date, p_description, p_request_id
); $$;

create or replace function public.record_project_owner_capital_movement(
  p_project_id uuid,
  p_movement_type text,
  p_amount numeric,
  p_effective_date date,
  p_description text,
  p_request_id uuid
)
returns uuid
language sql
security invoker
set search_path = public, private, pg_temp
as $$ select private.post_project_owner_capital_movement(
  p_project_id, p_movement_type, p_amount, p_effective_date, p_description, p_request_id, null
); $$;

create or replace function public.reverse_project_owner_capital_movement(
  p_movement_id uuid,
  p_effective_date date,
  p_description text,
  p_request_id uuid
)
returns uuid
language sql
security invoker
set search_path = public, private, pg_temp
as $$ select private.reverse_project_owner_capital_movement(
  p_movement_id, p_effective_date, p_description, p_request_id
); $$;

revoke all on function public.prevent_project_owner_capital_movement_mutation() from public, anon, authenticated;
revoke all on function private.post_project_owner_capital_movement(uuid,text,numeric,date,text,uuid,uuid) from public, anon;
revoke all on function private.reverse_project_owner_capital_movement(uuid,date,text,uuid) from public, anon;
revoke all on function private.confirm_project_owner_capital_basis(uuid,numeric,date,text,uuid) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.post_project_owner_capital_movement(uuid,text,numeric,date,text,uuid,uuid) to authenticated;
grant execute on function private.reverse_project_owner_capital_movement(uuid,date,text,uuid) to authenticated;
grant execute on function private.confirm_project_owner_capital_basis(uuid,numeric,date,text,uuid) to authenticated;

revoke all on function public.confirm_project_owner_capital_basis(uuid,numeric,date,text,uuid) from public, anon;
revoke all on function public.record_project_owner_capital_movement(uuid,text,numeric,date,text,uuid) from public, anon;
revoke all on function public.reverse_project_owner_capital_movement(uuid,date,text,uuid) from public, anon;
grant execute on function public.confirm_project_owner_capital_basis(uuid,numeric,date,text,uuid) to authenticated;
grant execute on function public.record_project_owner_capital_movement(uuid,text,numeric,date,text,uuid) to authenticated;
grant execute on function public.reverse_project_owner_capital_movement(uuid,date,text,uuid) to authenticated;

commit;
