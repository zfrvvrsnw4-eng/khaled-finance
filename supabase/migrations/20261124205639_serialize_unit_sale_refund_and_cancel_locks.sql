CREATE OR REPLACE FUNCTION private.record_unit_sale_refund(
  p_receipt_id uuid,
  p_refund_date timestamptz,
  p_notes text,
  p_request_id uuid
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, private, pg_temp
AS $function$
DECLARE
  v_sale_id uuid;
  v_receipt public.unit_sale_receipts%ROWTYPE;
  v_sale public.unit_sales%ROWTYPE;
  v_tx public.transactions%ROWTYPE;
  v_account public.accounts%ROWTYPE;
  v_existing public.unit_sale_refunds%ROWTYPE;
  v_cash_balance numeric(18,2);
  v_reversal_id uuid;
  v_refund_id uuid;
  v_reason text;
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'') NOT IN ('owner','operator') THEN
    RAISE EXCEPTION 'غير مصرح برد تحصيلات بيع الوحدات';
  END IF;
  IF p_receipt_id IS NULL OR p_request_id IS NULL THEN
    RAISE EXCEPTION 'إيصال التحصيل ورقم الطلب مطلوبان';
  END IF;
  PERFORM private.require_financial_record_org('unit_sale_receipts', p_receipt_id);
  PERFORM pg_advisory_xact_lock(hashtextextended('unit-sale-refund:' || p_request_id::text, 0));
  SELECT * INTO v_existing FROM public.unit_sale_refunds WHERE request_id = p_request_id;
  IF FOUND THEN
    IF v_existing.receipt_id IS DISTINCT FROM p_receipt_id THEN RAISE EXCEPTION 'رقم الطلب مستخدم لرد مختلف'; END IF;
    RETURN v_existing.id;
  END IF;
  -- Lock parent sale before receipt, matching cancellation lock order.
  SELECT sale_id INTO v_sale_id FROM public.unit_sale_receipts WHERE id = p_receipt_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'إيصال التحصيل غير موجود'; END IF;
  SELECT * INTO v_sale FROM public.unit_sales WHERE id = v_sale_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'عقد البيع غير نشط'; END IF;
  SELECT * INTO v_receipt FROM public.unit_sale_receipts WHERE id = p_receipt_id FOR UPDATE;
  IF NOT FOUND OR v_receipt.sale_id IS DISTINCT FROM v_sale.id OR v_receipt.status <> 'completed' THEN
    RAISE EXCEPTION 'إيصال التحصيل غير نشط أو سبق رده';
  END IF;
  IF COALESCE(v_receipt.reference_number,'') LIKE 'RESERVATION-%' THEN
    RAISE EXCEPTION 'هذه دفعة محولة من عربون حجز؛ سيتم عكسها تلقائيًا عند إلغاء عقد البيع';
  END IF;
  SELECT * INTO v_tx FROM public.transactions WHERE id = v_receipt.transaction_id FOR UPDATE;
  IF NOT FOUND OR v_tx.status <> 'active' OR v_tx.reversal_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'الحركة المالية الأصلية غير نشطة أو سبق عكسها';
  END IF;
  IF v_tx.transaction_type <> 'income' OR v_tx.to_account_id IS DISTINCT FROM v_receipt.account_id OR v_tx.from_account_id IS NULL THEN
    RAISE EXCEPTION 'الحركة الأصلية لا تطابق إيصال التحصيل';
  END IF;
  SELECT * INTO v_account FROM public.accounts WHERE id = v_receipt.account_id FOR UPDATE;
  IF NOT FOUND OR NOT v_account.is_active OR v_account.account_type NOT IN ('cash','bank') OR v_account.currency <> 'EGP' THEN
    RAISE EXCEPTION 'حساب التحصيل الأصلي ليس خزينة أو بنكًا نشطًا بالجنيه المصري';
  END IF;
  SELECT v_account.opening_balance + COALESCE(SUM(jl.debit - jl.credit),0) INTO v_cash_balance
  FROM public.journal_lines jl JOIN public.journal_entries je ON je.id = jl.journal_entry_id
  WHERE jl.account_id = v_account.id AND je.status = 'posted';
  IF v_cash_balance < v_receipt.amount THEN
    RAISE EXCEPTION 'رصيد الخزينة أو البنك الأصلي غير كافٍ لرد كامل الإيصال. الرصيد الحالي: %', v_cash_balance;
  END IF;
  v_reason := 'رد كامل لتحصيل بيع الوحدة - إيصال ' || left(v_receipt.id::text,8)
    || COALESCE(' - ' || nullif(btrim(p_notes),''),'');
  v_reversal_id := public.reverse_transaction_journal(v_tx.id, v_reason);
  UPDATE public.transactions SET status = 'cancelled' WHERE id = v_tx.id AND status = 'active';
  UPDATE public.unit_sale_receipts SET status = 'reversed' WHERE id = v_receipt.id AND status = 'completed';
  INSERT INTO public.unit_sale_refunds(
    sale_id, receipt_id, account_id, amount, refund_date, notes, request_id,
    transaction_id, reversal_journal_entry_id, created_by, organization_id
  ) VALUES (
    v_sale.id, v_receipt.id, v_receipt.account_id, v_receipt.amount,
    COALESCE(p_refund_date,now()), nullif(btrim(p_notes),''), p_request_id,
    v_tx.id, v_reversal_id, auth.uid(), v_sale.organization_id
  ) RETURNING id INTO v_refund_id;
  INSERT INTO public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by)
  VALUES (
    v_tx.id,'cancelled',to_jsonb(v_tx),
    jsonb_build_object('status','cancelled','reversal_journal_entry_id',v_reversal_id),
    v_reason,auth.uid()
  );
  RETURN v_refund_id;
END;
$function$;
