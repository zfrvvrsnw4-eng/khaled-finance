create table if not exists private.project_cash_opening_balance_reversals (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  account_id uuid not null references public.accounts(id),
  original_journal_entry_id uuid not null references public.journal_entries(id),
  reversal_journal_entry_id uuid not null references public.journal_entries(id),
  amount numeric(18,2) not null check (amount > 0),
  created_by uuid not null,
  created_at timestamptz not null default now(),
  unique (organization_id, original_journal_entry_id),
  unique (organization_id, account_id, original_journal_entry_id)
);
alter table private.project_cash_opening_balance_reversals enable row level security;
revoke all on private.project_cash_opening_balance_reversals from public, anon, authenticated;

create or replace function private.reverse_erroneous_revenue_account_opening_balance()
returns uuid language plpgsql security definer
set search_path = pg_catalog, public, private, pg_temp
as $function$
declare
  v_org_id uuid;
  v_account_id uuid := '28aee462-f002-4cc5-988a-d8893511362b';
  v_original_entry_id uuid := '381a0f52-a98c-43c9-95b3-1c156640ed7d';
  v_account public.accounts%rowtype;
  v_existing uuid;
  v_reversal_id uuid;
  v_line_count integer;
  v_debit numeric(18,2);
  v_credit numeric(18,2);
  v_account_debit numeric(18,2);
  v_account_credit numeric(18,2);
  v_equity_debit numeric(18,2);
  v_equity_credit numeric(18,2);
begin
  if auth.uid() is null or public.current_user_role() <> 'owner' then
    raise exception 'عكس القيد الافتتاحي متاح لمالك المؤسسة فقط';
  end if;
  perform private.require_current_organization();
  perform private.require_financial_record_org('accounts', v_account_id);
  v_org_id := private.current_organization_id();

  select * into v_account from public.accounts
  where id = v_account_id and organization_id = v_org_id for update;
  if not found or v_account.account_name <> 'حساب عوائد'
     or v_account.account_type <> 'bank' or v_account.currency <> 'EGP'
     or v_account.normal_balance <> 'debit' then
    raise exception 'حساب عوائد لا يطابق بيانات الحساب المعتمدة لعكس القيد';
  end if;

  select reversal_journal_entry_id into v_existing
  from private.project_cash_opening_balance_reversals
  where organization_id = v_org_id and original_journal_entry_id = v_original_entry_id;
  if v_existing is not null then return v_existing; end if;

  perform 1 from public.journal_entries
  where id = v_original_entry_id and organization_id = v_org_id
    and entry_number = 430 and status = 'posted' and transaction_id is null
    and description = 'قيد افتتاحي للحساب: حساب عوائد' for update;
  if not found then raise exception 'القيد الافتتاحي رقم 430 غير موجود أو تغير؛ لم يتم إجراء أي تعديل'; end if;

  select count(*),coalesce(sum(debit),0),coalesce(sum(credit),0),
    coalesce(sum(debit) filter (where account_id=v_account_id),0),
    coalesce(sum(credit) filter (where account_id=v_account_id),0),
    coalesce(sum(debit) filter (where account_id='fa335f5e-cac4-4d86-912a-e28107a4c537'::uuid),0),
    coalesce(sum(credit) filter (where account_id='fa335f5e-cac4-4d86-912a-e28107a4c537'::uuid),0)
  into v_line_count,v_debit,v_credit,v_account_debit,v_account_credit,v_equity_debit,v_equity_credit
  from public.journal_lines where journal_entry_id=v_original_entry_id and organization_id=v_org_id;

  if v_line_count<>2 or v_debit<>10000000 or v_credit<>10000000
     or v_account_debit<>10000000 or v_account_credit<>0
     or v_equity_debit<>0 or v_equity_credit<>10000000 then
    raise exception 'تفاصيل القيد رقم 430 لا تطابق مبلغ 10,000,000 جنيه؛ تم إيقاف العكس لحماية الحساب';
  end if;

  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(now(),'عكس القيد الافتتاحي رقم 430 - حساب عوائد (10,000,000 جنيه)','draft',null,v_org_id)
  returning id into v_reversal_id;

  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  select v_reversal_id,account_id,credit,debit,'عكس القيد الافتتاحي رقم 430 - حساب عوائد',v_org_id
  from public.journal_lines where journal_entry_id=v_original_entry_id and organization_id=v_org_id;

  update public.journal_entries set status='posted'
  where id=v_reversal_id and organization_id=v_org_id and status='draft';
  if not found then raise exception 'تعذر ترحيل القيد العكسي'; end if;

  insert into private.project_cash_opening_balance_reversals(
    organization_id,account_id,original_journal_entry_id,reversal_journal_entry_id,amount,created_by
  ) values(v_org_id,v_account_id,v_original_entry_id,v_reversal_id,10000000,auth.uid());
  return v_reversal_id;
end;
$function$;

revoke all on function private.reverse_erroneous_revenue_account_opening_balance() from public,anon;
grant execute on function private.reverse_erroneous_revenue_account_opening_balance() to authenticated;

create or replace function public.reverse_erroneous_revenue_account_opening_balance()
returns uuid language sql
set search_path = pg_catalog, public, private, pg_temp
as $function$ select private.reverse_erroneous_revenue_account_opening_balance(); $function$;

revoke all on function public.reverse_erroneous_revenue_account_opening_balance() from public,anon;
grant execute on function public.reverse_erroneous_revenue_account_opening_balance() to authenticated;