CREATE OR REPLACE FUNCTION private.reverse_investor_settlement_payment(
  p_payment_id uuid,
  p_reason text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_payment public.settlement_payments%ROWTYPE;
  v_transaction public.transactions%ROWTYPE;
  v_reversal_entry_id uuid;
  v_payable_account_id uuid;
  v_org_id uuid;
BEGIN
  v_org_id := private.require_financial_record_org('settlement_payments', p_payment_id);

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
    AND organization_id = v_org_id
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
    AND organization_id = v_org_id
  FOR UPDATE;
  IF NOT FOUND OR v_transaction.status <> 'active' OR v_transaction.reversal_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'الحركة المالية المرتبطة بالصرف غير نشطة أو سبق عكسها';
  END IF;

  v_reversal_entry_id := public.reverse_transaction_journal(
    v_payment.transaction_id,
    'عكس صرف تسوية: ' || btrim(p_reason)
  );

  -- A payout reversal restores the investor payable balance. If that liability
  -- account was inactive after being fully settled, reactivate the same account
  -- so the restored payable can be paid again without creating an empty account.
  SELECT a.id INTO v_payable_account_id
  FROM public.journal_lines jl
  JOIN public.accounts a ON a.id = jl.account_id
  WHERE jl.journal_entry_id = v_payment.journal_entry_id
    AND jl.debit > 0
    AND a.organization_id = v_org_id
    AND a.account_type = 'liability'
    AND a.account_category = 'investor_profit_payable'
    AND NOT a.is_active
  ORDER BY jl.debit DESC, a.created_at
  LIMIT 1
  FOR UPDATE OF a;

  IF v_payable_account_id IS NOT NULL THEN
    UPDATE public.accounts
    SET is_active = true
    WHERE id = v_payable_account_id
      AND organization_id = v_org_id
      AND account_category = 'investor_profit_payable';
  END IF;

  UPDATE public.transactions
  SET status = 'cancelled',
      reversal_journal_entry_id = v_reversal_entry_id
  WHERE id = v_payment.transaction_id
    AND organization_id = v_org_id;

  UPDATE public.settlement_payments
  SET status = 'reversed',
      reversal_journal_entry_id = v_reversal_entry_id,
      reversed_at = now(),
      reversed_by = auth.uid(),
      reversal_reason = btrim(p_reason)
  WHERE id = p_payment_id
    AND organization_id = v_org_id;

  INSERT INTO public.transaction_audit_log (
    transaction_id, action, old_data, new_data, reason, performed_by, organization_id
  ) VALUES (
    v_transaction.id, 'cancelled', to_jsonb(v_transaction),
    jsonb_build_object('status', 'cancelled', 'reversal_journal_entry_id', v_reversal_entry_id, 'settlement_payment_id', p_payment_id),
    btrim(p_reason), auth.uid(), v_org_id
  );

  RETURN v_reversal_entry_id;
END;
$function$;
