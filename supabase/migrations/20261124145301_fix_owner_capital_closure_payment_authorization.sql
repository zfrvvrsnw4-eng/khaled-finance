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
