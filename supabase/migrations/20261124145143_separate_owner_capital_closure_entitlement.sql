begin;

alter table public.project_closures
  add column if not exists owner_capital_profit_due numeric not null default 0;
alter table public.project_closures
  drop constraint if exists project_closures_owner_capital_profit_due_check;
alter table public.project_closures
  add constraint project_closures_owner_capital_profit_due_check
  check (owner_capital_profit_due >= 0);

create unique index if not exists project_closures_organization_id_id_uidx
  on public.project_closures(organization_id,id);

create table if not exists public.project_owner_capital_closure_payments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  closure_id uuid not null,
  account_id uuid not null,
  amount numeric not null check (amount > 0),
  payment_date timestamptz not null default now(),
  reference_number text,
  notes text,
  request_id uuid not null,
  transaction_id uuid not null,
  journal_entry_id uuid not null,
  status text not null default 'completed' check (status in ('completed','reversed')),
  reversal_journal_entry_id uuid,
  reversed_at timestamptz,
  reversed_by uuid,
  reversal_reason text,
  created_at timestamptz not null default now(),
  constraint project_owner_capital_closure_payments_org_id_key unique (organization_id,id),
  constraint project_owner_capital_closure_payments_request_key unique (organization_id,request_id),
  constraint project_owner_capital_closure_payments_transaction_key unique (transaction_id),
  constraint project_owner_capital_closure_payments_journal_key unique (journal_entry_id),
  constraint project_owner_capital_closure_payments_closure_fkey
    foreign key (organization_id,closure_id)
    references public.project_closures(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_account_fkey
    foreign key (organization_id,account_id)
    references public.accounts(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_transaction_fkey
    foreign key (organization_id,transaction_id)
    references public.transactions(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_journal_fkey
    foreign key (organization_id,journal_entry_id)
    references public.journal_entries(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_reversal_fkey
    foreign key (organization_id,reversal_journal_entry_id)
    references public.journal_entries(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_reversed_fields_check
    check (
      (status = 'completed' and reversal_journal_entry_id is null and reversed_at is null and reversed_by is null and reversal_reason is null)
      or
      (status = 'reversed' and reversal_journal_entry_id is not null and reversed_at is not null and reversed_by is not null and reversal_reason is not null)
    )
);

create index if not exists project_owner_capital_closure_payments_closure_idx
  on public.project_owner_capital_closure_payments(organization_id,closure_id,status);

alter table public.project_owner_capital_closure_payments enable row level security;
drop policy if exists project_owner_capital_closure_payments_tenant_read on public.project_owner_capital_closure_payments;
create policy project_owner_capital_closure_payments_tenant_read
on public.project_owner_capital_closure_payments
for select to authenticated
using (
  organization_id = (select private.current_organization_id())
  and (select private.has_active_financial_access(project_owner_capital_closure_payments.organization_id))
);
revoke all on table public.project_owner_capital_closure_payments from anon,authenticated;
grant select on table public.project_owner_capital_closure_payments to authenticated;

drop trigger if exists trg_assign_organization_id on public.project_owner_capital_closure_payments;
create trigger trg_assign_organization_id
before insert or update on public.project_owner_capital_closure_payments
for each row execute function private.assign_financial_organization_id();

create or replace function private.record_project_owner_capital_closure_payment(
  p_closure_id uuid,
  p_account_id uuid,
  p_amount numeric,
  p_payment_date timestamptz,
  p_reference_number text,
  p_notes text,
  p_request_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_closure public.project_closures%rowtype;
  v_cash public.accounts%rowtype;
  v_existing public.project_owner_capital_closure_payments%rowtype;
  v_payable_account uuid;
  v_transaction uuid;
  v_entry uuid;
  v_payment uuid;
  v_paid numeric(18,2);
  v_available numeric(18,2);
  v_payable_available numeric(18,2);
  v_due numeric(18,2);
  v_description text;
  v_org_id uuid;
begin
  perform private.require_financial_record_org('project_closures',p_closure_id);
  perform private.require_financial_record_org('accounts',p_account_id);
  if auth.uid() is null or coalesce(public.current_user_role(),'') <> 'owner' then
    raise exception 'صرف أرباح رأس مال المالك بعد إقفال المشروع متاح للمالك فقط';
  end if;
  if p_request_id is null or p_amount is null or p_amount <= 0 then
    raise exception 'مبلغ الصرف ورقم الطلب مطلوبان';
  end if;

  v_org_id := private.current_organization_id();
  perform pg_advisory_xact_lock(hashtextextended('owner-capital-closure-payment:'||p_request_id::text,0));

  select * into v_existing
  from public.project_owner_capital_closure_payments
  where organization_id=v_org_id and request_id=p_request_id;
  if found then
    if v_existing.closure_id is distinct from p_closure_id
       or v_existing.account_id is distinct from p_account_id
       or v_existing.amount is distinct from p_amount
       or v_existing.payment_date is distinct from coalesce(p_payment_date,now())
    then
      raise exception 'رقم طلب الصرف مستخدم لعملية مختلفة';
    end if;
    return v_existing.id;
  end if;

  select * into v_closure
  from public.project_closures
  where id=p_closure_id and organization_id=v_org_id
  for update;
  if not found then raise exception 'سجل إقفال المشروع غير موجود'; end if;

  select coalesce(sum(amount),0)
  into v_paid
  from public.project_owner_capital_closure_payments
  where organization_id=v_org_id and closure_id=p_closure_id and status='completed';
  v_due := greatest(v_closure.owner_capital_profit_due-v_paid,0);
  if p_amount > v_due then
    raise exception 'مبلغ الصرف يتجاوز مستحق ربح رأس مال المالك المتبقي. المتبقي: %',v_due;
  end if;

  select * into v_cash
  from public.accounts
  where id=p_account_id and organization_id=v_org_id
  for update;
  if not found or not v_cash.is_active or v_cash.account_type not in ('cash','bank')
     or v_cash.account_name ilike '%test%' or v_cash.account_name ilike '%تجريب%' then
    raise exception 'اختر خزينة أو حسابًا بنكيًا نشطًا';
  end if;
  if v_cash.currency <> 'EGP' or v_cash.normal_balance <> 'debit' then
    raise exception 'حساب الصرف يجب أن يكون بالجنيه المصري وطبيعته مدينة';
  end if;
  if v_cash.project_id is distinct from v_closure.project_id then
    raise exception 'حساب الصرف مرتبط بمشروع آخر';
  end if;

  select v_cash.opening_balance+coalesce(sum(jl.debit-jl.credit),0)
  into v_available
  from public.journal_lines jl
  join public.journal_entries je
    on je.organization_id=jl.organization_id and je.id=jl.journal_entry_id
  where jl.organization_id=v_org_id and jl.account_id=v_cash.id and je.status='posted';
  if v_available < p_amount then
    raise exception 'رصيد الحساب غير كافٍ. المتاح: %، المطلوب: %',v_available,p_amount;
  end if;

  perform pg_advisory_xact_lock(hashtextextended('owner-capital-closure-profit:'||v_closure.project_id::text,0));
  select id into v_payable_account
  from public.accounts
  where organization_id=v_org_id and project_id=v_closure.project_id
    and account_type='liability' and account_category='owner_capital_profit_payable'
    and currency='EGP' and normal_balance='credit' and is_active
  order by created_at limit 1 for update;
  if v_payable_account is null then
    raise exception 'لا يوجد حساب التزام معتمد لأرباح رأس مال المالك؛ أعد مراجعة إقفال المشروع';
  end if;

  select a.opening_balance+coalesce(sum(jl.credit-jl.debit),0)
  into v_payable_available
  from public.accounts a
  left join public.journal_lines jl on jl.organization_id=a.organization_id and jl.account_id=a.id
  left join public.journal_entries je on je.organization_id=jl.organization_id and je.id=jl.journal_entry_id and je.status='posted'
  where a.organization_id=v_org_id and a.id=v_payable_account
  group by a.id,a.opening_balance;
  if v_payable_available is null or v_payable_available < p_amount then
    raise exception 'رصيد التزام أرباح رأس مال المالك غير كافٍ. المتاح: %، المطلوب: %',
      coalesce(v_payable_available,0),p_amount;
  end if;

  v_description := 'صرف أرباح رأس مال المالك بعد إقفال المشروع - '||v_closure.closing_date::text;
  insert into public.transactions(
    transaction_type,amount,transaction_date,description,project_id,from_account_id,to_account_id,organization_id
  ) values(
    'profit',p_amount,coalesce(p_payment_date,now()),v_description,v_closure.project_id,v_cash.id,v_payable_account,v_org_id
  ) returning id into v_transaction;

  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(coalesce(p_payment_date,now()),v_description,'draft',v_transaction,v_org_id)
  returning id into v_entry;

  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  values
    (v_entry,v_payable_account,p_amount,0,'تخفيض التزام أرباح رأس مال المالك',v_org_id),
    (v_entry,v_cash.id,0,p_amount,'صرف أرباح رأس مال المالك من الخزينة',v_org_id);
  perform public.post_journal_entry(v_entry);

  insert into public.project_owner_capital_closure_payments(
    organization_id,closure_id,account_id,amount,payment_date,reference_number,notes,
    request_id,transaction_id,journal_entry_id
  ) values(
    v_org_id,p_closure_id,p_account_id,p_amount,coalesce(p_payment_date,now()),
    nullif(btrim(p_reference_number),''),nullif(btrim(p_notes),''),p_request_id,v_transaction,v_entry
  ) returning id into v_payment;

  insert into public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by)
  values(
    v_transaction,'owner_capital_closure_profit_paid','{}'::jsonb,
    jsonb_build_object('closure_payment_id',v_payment,'amount',p_amount,'account_id',p_account_id,'journal_entry_id',v_entry),
    'صرف أرباح رأس مال المالك بعد إقفال المشروع',auth.uid()
  );
  return v_payment;
end;
$$;

create or replace function private.reverse_project_owner_capital_closure_payment(
  p_payment_id uuid,
  p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_payment public.project_owner_capital_closure_payments%rowtype;
  v_transaction public.transactions%rowtype;
  v_reversal uuid;
  v_org_id uuid;
begin
  v_org_id := private.current_organization_id();
  if auth.uid() is null or coalesce(public.current_user_role(),'') <> 'owner' then
    raise exception 'عكس صرف أرباح رأس مال المالك متاح للمالك فقط';
  end if;
  if p_reason is null or length(btrim(p_reason)) < 3 then
    raise exception 'يجب إدخال سبب واضح لعكس الصرف';
  end if;

  select * into v_payment
  from public.project_owner_capital_closure_payments
  where id=p_payment_id and organization_id=v_org_id
  for update;
  if not found then
    raise exception 'عملية صرف أرباح رأس مال المالك غير موجودة في المؤسسة الحالية';
  end if;
  perform private.require_financial_record_org('project_closures',v_payment.closure_id);

  if v_payment.status <> 'completed' then
    raise exception 'عملية الصرف غير موجودة أو معكوسة مسبقًا';
  end if;

  select * into v_transaction
  from public.transactions
  where id=v_payment.transaction_id and organization_id=v_org_id
  for update;
  if not found or v_transaction.status <> 'active' or v_transaction.reversal_journal_entry_id is not null then
    raise exception 'الحركة المالية المرتبطة بالصرف غير نشطة أو سبق عكسها';
  end if;

  v_reversal := public.reverse_transaction_journal(v_payment.transaction_id,p_reason);
  update public.transactions
  set status='cancelled',reversal_journal_entry_id=v_reversal
  where id=v_payment.transaction_id and organization_id=v_org_id and status='active';
  if not found then raise exception 'تعذر عكس الحركة المالية المرتبطة بالصرف'; end if;

  update public.project_owner_capital_closure_payments
  set status='reversed',reversal_journal_entry_id=v_reversal,
      reversed_at=now(),reversed_by=auth.uid(),reversal_reason=btrim(p_reason)
  where id=p_payment_id and organization_id=v_org_id and status='completed';
  if not found then raise exception 'تعذر تحديث حالة الصرف'; end if;

  insert into public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by)
  values(
    v_transaction.id,'owner_capital_closure_payment_reversed',to_jsonb(v_transaction),
    jsonb_build_object('payment_id',p_payment_id,'status','reversed','reversal_journal_entry_id',v_reversal),
    btrim(p_reason),auth.uid()
  );
  return v_reversal;
end;
$$;

create or replace function public.record_project_owner_capital_closure_payment(
  p_closure_id uuid,
  p_account_id uuid,
  p_amount numeric,
  p_payment_date timestamptz,
  p_reference_number text,
  p_notes text,
  p_request_id uuid
)
returns uuid
language sql
security invoker
set search_path = public, private, pg_temp
as $$ select private.record_project_owner_capital_closure_payment(
  p_closure_id,p_account_id,p_amount,p_payment_date,p_reference_number,p_notes,p_request_id
); $$;

create or replace function public.reverse_project_owner_capital_closure_payment(
  p_payment_id uuid,
  p_reason text
)
returns uuid
language sql
security invoker
set search_path = public, private, pg_temp
as $$ select private.reverse_project_owner_capital_closure_payment(p_payment_id,p_reason); $$;

revoke all on function private.record_project_owner_capital_closure_payment(uuid,uuid,numeric,timestamp with time zone,text,text,uuid) from public,anon;
revoke all on function private.reverse_project_owner_capital_closure_payment(uuid,text) from public,anon;
grant usage on schema private to authenticated;
grant execute on function private.record_project_owner_capital_closure_payment(uuid,uuid,numeric,timestamp with time zone,text,text,uuid) to authenticated;
grant execute on function private.reverse_project_owner_capital_closure_payment(uuid,text) to authenticated;

revoke all on function public.record_project_owner_capital_closure_payment(uuid,uuid,numeric,timestamp with time zone,text,text,uuid) from public,anon;
revoke all on function public.reverse_project_owner_capital_closure_payment(uuid,text) from public,anon;
grant execute on function public.record_project_owner_capital_closure_payment(uuid,uuid,numeric,timestamp with time zone,text,text,uuid) to authenticated;
grant execute on function public.reverse_project_owner_capital_closure_payment(uuid,text) to authenticated;

do $migration$
declare
  v_definition text;
  v_old text;
  v_new text;
begin
  v_definition := pg_get_functiondef('private.close_project_after_reconciliation(uuid,uuid,date,text)'::regprocedure);

  v_old := '  v_owner_profit_due numeric(18,2);';
  v_new := v_old || E'\n  v_owner_capital_profit_due numeric(18,2);\n  v_owner_capital_balance numeric(18,2);\n  v_owner_capital_payable_account uuid;\n  v_owner_capital_distribution_account uuid;\n  v_owner_capital_accrual_entry uuid;\n  v_owner_capital_accrual_description text;';
  if position(v_old in v_definition)=0 then raise exception 'Could not locate closure declaration anchor: owner_profit_due'; end if;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := '  IF NOT FOUND OR v_settlement.status<>''approved'' OR v_settlement.period_end<>p_closing_date THEN
    RAISE EXCEPTION ''يجب اختيار تسوية نهائية معتمدة تنتهي في تاريخ الإقفال'';
  END IF;';
  v_new := v_old || E'\n  IF NOT EXISTS (SELECT 1 FROM public.settlement_owner_capital_snapshots WHERE settlement_id=p_final_settlement_id) THEN\n    RAISE EXCEPTION ''التسوية النهائية لا تحتوي على لقطة معتمدة لرأس مال المالك'';\n  END IF;';
  if position(v_old in v_definition)=0 then raise exception 'Could not locate closure final-settlement anchor'; end if;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := '  IF v_capital_outstanding>0.01 THEN
    RAISE EXCEPTION ''لا يمكن الإقفال قبل تسوية رأس مال كل مستثمر. إجمالي الرصيد غير المسوى: %'',v_capital_outstanding;
  END IF;';
  v_new := v_old || E'\n\n  SELECT COALESCE(SUM(signed_amount),0) INTO v_owner_capital_balance\n  FROM public.project_owner_capital_movements\n  WHERE project_id=p_project_id AND effective_date<=p_closing_date;\n  IF ABS(v_owner_capital_balance)>0.01 THEN\n    RAISE EXCEPTION ''لا يمكن الإقفال قبل رد أصل رأس مال المالك. الرصيد المتبقي: %'',v_owner_capital_balance;\n  END IF;';
  if position(v_old in v_definition)=0 then raise exception 'Could not locate owner principal closure anchor'; end if;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := '  SELECT COALESCE(SUM(a.net_payable),0) INTO v_owner_profit_due
  FROM public.settlement_allocations a
  JOIN public.project_settlements s ON s.id=a.settlement_id
  WHERE s.project_id=p_project_id AND s.status=''approved'' AND a.party_type=''owner'';';
  v_new := v_old || E'\n\n  SELECT COALESCE(SUM(a.net_payable),0) INTO v_owner_capital_profit_due\n  FROM public.settlement_allocations a\n  JOIN public.project_settlements s ON s.id=a.settlement_id\n  WHERE s.project_id=p_project_id AND s.status=''approved'' AND a.party_type=''owner_capital'';';
  if position(v_old in v_definition)=0 then raise exception 'Could not locate owner profit due anchor'; end if;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := '  IF ABS(v_project_cash_available-v_owner_profit_due)>0.01 THEN
    RAISE EXCEPTION ''يجب تسوية رصيد خزينة المشروع مع مستحق المالك قبل الإقفال. المتاح: %، المستحق: %'',v_project_cash_available,v_owner_profit_due;
  END IF;';
  v_new := '  IF ABS(v_project_cash_available-(v_owner_profit_due+v_owner_capital_profit_due))>0.01 THEN
    RAISE EXCEPTION ''يجب تسوية رصيد خزينة المشروع مع مستحقات الوالد والمالك قبل الإقفال. المتاح: %، المستحق: %'',v_project_cash_available,(v_owner_profit_due+v_owner_capital_profit_due);
  END IF;';
  if position(v_old in v_definition)=0 then raise exception 'Could not locate closure cash reconciliation anchor'; end if;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := '  INSERT INTO public.project_closures(
    project_id,final_settlement_id,closing_date,capital_returned,owner_profit_due,notes,closed_by
  ) VALUES(
    p_project_id,p_final_settlement_id,p_closing_date,v_capital_returned,v_owner_profit_due,NULLIF(btrim(p_notes),''''),auth.uid()
  ) RETURNING id INTO v_closure_id;';
  v_new := '  INSERT INTO public.project_closures(
    project_id,final_settlement_id,closing_date,capital_returned,owner_profit_due,owner_capital_profit_due,notes,closed_by
  ) VALUES(
    p_project_id,p_final_settlement_id,p_closing_date,v_capital_returned,v_owner_profit_due,v_owner_capital_profit_due,NULLIF(btrim(p_notes),''''),auth.uid()
  ) RETURNING id INTO v_closure_id;';
  if position(v_old in v_definition)=0 then raise exception 'Could not locate closure insert anchor'; end if;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := '  UPDATE public.projects SET status=''completed'' WHERE id=p_project_id AND status=''active'';';
  v_new := E'  IF v_owner_capital_profit_due > 0.01 THEN\n' ||
    '    SELECT id INTO v_owner_capital_payable_account FROM public.accounts' || E'\n' ||
    '    WHERE project_id=p_project_id AND account_type=''liability''' || E'\n' ||
    '      AND account_category=''owner_capital_profit_payable'' AND currency=''EGP'' AND normal_balance=''credit'' AND is_active' || E'\n' ||
    '    ORDER BY created_at LIMIT 1 FOR UPDATE;' || E'\n' ||
    '    IF v_owner_capital_payable_account IS NULL THEN' || E'\n' ||
    '      INSERT INTO public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category)' || E'\n' ||
    '      SELECT ''أرباح رأس مال المالك المستحقة - ''||p.project_name,''liability'',p.id,''EGP'',0,true,''credit'',''owner_capital_profit_payable''' || E'\n' ||
    '      FROM public.projects p WHERE p.id=p_project_id' || E'\n' ||
    '      RETURNING id INTO v_owner_capital_payable_account;' || E'\n' ||
    '    END IF;' || E'\n' ||
    '    SELECT id INTO v_owner_capital_distribution_account FROM public.accounts' || E'\n' ||
    '    WHERE project_id=p_project_id AND account_type=''equity''' || E'\n' ||
    '      AND account_category=''owner_capital_profit_distribution'' AND currency=''EGP'' AND normal_balance=''credit'' AND is_active' || E'\n' ||
    '    ORDER BY created_at LIMIT 1 FOR UPDATE;' || E'\n' ||
    '    IF v_owner_capital_distribution_account IS NULL THEN' || E'\n' ||
    '      INSERT INTO public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category)' || E'\n' ||
    '      SELECT ''توزيعات أرباح رأس مال المالك - ''||p.project_name,''equity'',p.id,''EGP'',0,true,''credit'',''owner_capital_profit_distribution''' || E'\n' ||
    '      FROM public.projects p WHERE p.id=p_project_id' || E'\n' ||
    '      RETURNING id INTO v_owner_capital_distribution_account;' || E'\n' ||
    '    END IF;' || E'\n' ||
    '    v_owner_capital_accrual_description:=''إثبات أرباح رأس مال المالك عند إقفال المشروع - ''||p_closing_date::text;' || E'\n' ||
    '    INSERT INTO public.journal_entries(entry_date,description,status,transaction_id)' || E'\n' ||
    '    VALUES(p_closing_date,v_owner_capital_accrual_description,''draft'',NULL)' || E'\n' ||
    '    RETURNING id INTO v_owner_capital_accrual_entry;' || E'\n' ||
    '    INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description)' || E'\n' ||
    '    VALUES(v_owner_capital_accrual_entry,v_owner_capital_distribution_account,v_owner_capital_profit_due,0,''توزيع أرباح رأس مال المالك عند الإقفال''),' || E'\n' ||
    '          (v_owner_capital_accrual_entry,v_owner_capital_payable_account,0,v_owner_capital_profit_due,''إثبات التزام أرباح رأس مال المالك'');' || E'\n' ||
    '    PERFORM public.post_journal_entry(v_owner_capital_accrual_entry);' || E'\n' ||
    '  END IF;' || E'\n\n' || v_old;
  if position(v_old in v_definition)=0 then raise exception 'Could not locate closure completion anchor'; end if;
  v_definition := replace(v_definition,v_old,v_new);

  execute v_definition;
end;
$migration$;

commit;
