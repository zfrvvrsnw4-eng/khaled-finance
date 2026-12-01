-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_unit_sale_receipt(p_sale_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_sale public.unit_sales%rowtype;
 v_unit public.project_units%rowtype;
 v_account public.accounts%rowtype;
 v_revenue_account_id uuid;
 v_existing public.unit_sale_receipts%rowtype;
 v_collected numeric(18,2);
 v_transaction_id uuid;
 v_receipt_id uuid;
 v_description text;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل تحصيلات بيع الوحدات'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ التحصيل ورقم الطلب مطلوبان'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-sale-receipt:'||p_request_id::text,0));
 select * into v_existing from public.unit_sale_receipts where request_id=p_request_id;
 if found then
  if v_existing.sale_id is distinct from p_sale_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لتحصيل مختلف'; end if;
  return v_existing.id;
 end if;
 select * into v_sale from public.unit_sales where id=p_sale_id and status='active' for update;
 if not found then raise exception 'عقد بيع الوحدة غير موجود أو ملغي'; end if;
 select * into v_unit from public.project_units where id=v_sale.unit_id;
 if not found then raise exception 'الوحدة المرتبطة بالعقد غير موجودة'; end if;
 select coalesce(sum(amount),0) into v_collected from public.unit_sale_receipts where sale_id=p_sale_id and status='completed';
 if p_amount>greatest(v_sale.sale_price-v_collected,0) then raise exception 'مبلغ التحصيل يتجاوز المتبقي على المشتري. المتبقي: %',greatest(v_sale.sale_price-v_collected,0); end if;
 select * into v_account from public.accounts where id=p_account_id for update;
 if not found or not v_account.is_active or v_account.account_type not in ('cash','bank') or v_account.currency<>'EGP' then raise exception 'اختر خزينة أو حسابًا بنكيًا نشطًا بالجنيه المصري'; end if;
 if v_account.project_id is not null and v_account.project_id<>v_unit.project_id then raise exception 'حساب التحصيل مرتبط بمشروع آخر'; end if;
 select id into v_revenue_account_id from public.accounts
 where project_id=v_unit.project_id and account_type='revenue' and currency='EGP' and is_active
 and account_name not ilike '%test%' and account_name not ilike '%تجريب%'
 order by created_at limit 1 for update;
 if v_revenue_account_id is null then raise exception 'لا يوجد حساب إيرادات نشط لهذا المشروع. أضف حساب إيرادات من قسم الحسابات أولًا'; end if;
 v_description:='تحصيل دفعة من بيع الوحدة '||v_unit.unit_code||' - '||v_sale.buyer_name;
 v_transaction_id:=public.record_and_post_transaction('income',p_amount,coalesce(p_receipt_date,now()),v_description,v_unit.project_id,null,v_revenue_account_id,p_account_id,p_request_id);
 insert into public.unit_sale_receipts(sale_id,account_id,amount,receipt_date,reference_number,notes,request_id,transaction_id)
 values(p_sale_id,p_account_id,p_amount,coalesce(p_receipt_date,now()),nullif(btrim(p_reference_number),''),nullif(btrim(p_notes),''),p_request_id,v_transaction_id)
 returning id into v_receipt_id;
 return v_receipt_id;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.reverse_investor_settlement_payment(p_payment_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_payment public.settlement_payments%ROWTYPE;
  v_transaction public.transactions%ROWTYPE;
  v_reversal_entry_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
  END IF;
  IF COALESCE(public.current_user_role(), '') <> 'owner' THEN
    RAISE EXCEPTION 'عكس صرف التسويات متاح للمالك فقط';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason)) < 3 THEN
    RAISE EXCEPTION 'يجب إدخال سبب واضح لعكس الصرف';
  END IF;

  SELECT * INTO v_payment
  FROM public.settlement_payments
  WHERE id = p_payment_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'سجل الصرف غير موجود';
  END IF;
  IF v_payment.status <> 'completed' THEN
    RAISE EXCEPTION 'عملية الصرف سبق عكسها';
  END IF;
  IF v_payment.payment_type <> 'profit_payout' THEN
    RAISE EXCEPTION 'نوع الصرف لا يدعم العكس من هذا الإجراء';
  END IF;

  SELECT * INTO v_transaction
  FROM public.transactions
  WHERE id = v_payment.transaction_id
  FOR UPDATE;
  IF NOT FOUND OR v_transaction.status <> 'active' OR v_transaction.reversal_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'الحركة المالية المرتبطة بالصرف غير نشطة أو سبق عكسها';
  END IF;

  v_reversal_entry_id := public.reverse_transaction_journal(
    v_payment.transaction_id,
    'عكس صرف تسوية: ' || btrim(p_reason)
  );

  UPDATE public.transactions
  SET status = 'cancelled',
      reversal_journal_entry_id = v_reversal_entry_id
  WHERE id = v_payment.transaction_id;

  UPDATE public.settlement_payments
  SET status = 'reversed',
      reversal_journal_entry_id = v_reversal_entry_id,
      reversed_at = now(),
      reversed_by = auth.uid(),
      reversal_reason = btrim(p_reason)
  WHERE id = p_payment_id;

  INSERT INTO public.transaction_audit_log (
    transaction_id, action, old_data, new_data, reason, performed_by
  ) VALUES (
    v_transaction.id, 'cancelled', to_jsonb(v_transaction),
    jsonb_build_object('status', 'cancelled', 'reversal_journal_entry_id', v_reversal_entry_id, 'settlement_payment_id', p_payment_id),
    btrim(p_reason), auth.uid()
  );

  RETURN v_reversal_entry_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.reverse_project_owner_closure_payment(p_payment_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_payment public.project_closure_payments%ROWTYPE;
  v_transaction public.transactions%ROWTYPE;
  v_reversal uuid;
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN
    RAISE EXCEPTION 'عكس صرف مستحقات المالك متاح للمالك فقط';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason))<3 THEN
    RAISE EXCEPTION 'يجب إدخال سبب واضح لعكس الصرف';
  END IF;
  SELECT * INTO v_payment FROM public.project_closure_payments WHERE id=p_payment_id FOR UPDATE;
  IF NOT FOUND OR v_payment.status<>'completed' THEN
    RAISE EXCEPTION 'عملية الصرف غير موجودة أو معكوسة مسبقًا';
  END IF;
  SELECT * INTO v_transaction FROM public.transactions WHERE id=v_payment.transaction_id FOR UPDATE;
  IF NOT FOUND OR v_transaction.status<>'active' OR v_transaction.reversal_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'الحركة المالية المرتبطة بالصرف غير نشطة أو سبق عكسها';
  END IF;
  v_reversal := public.reverse_transaction_journal(v_payment.transaction_id,p_reason);
  UPDATE public.transactions SET status='cancelled',reversal_journal_entry_id=v_reversal
  WHERE id=v_payment.transaction_id AND status='active';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر عكس الحركة المالية المرتبطة بالصرف'; END IF;
  UPDATE public.project_closure_payments SET status='reversed',reversal_journal_entry_id=v_reversal,
    reversed_at=now(),reversed_by=auth.uid(),reversal_reason=btrim(p_reason)
  WHERE id=p_payment_id AND status='completed';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر تحديث حالة الصرف'; END IF;
  INSERT INTO public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by)
  VALUES(v_transaction.id,'cancelled',to_jsonb(v_transaction),
    jsonb_build_object('payment_id',p_payment_id,'status','reversed','reversal_journal_entry_id',v_reversal),
    btrim(p_reason),auth.uid());
  RETURN v_reversal;
END;
$function$
;
