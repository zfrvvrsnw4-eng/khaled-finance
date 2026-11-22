ALTER TABLE public.settlement_payments
  ADD COLUMN IF NOT EXISTS transaction_id uuid,
  ADD COLUMN IF NOT EXISTS journal_entry_id uuid,
  ADD COLUMN IF NOT EXISTS request_id uuid;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'settlement_payments_transaction_id_fkey') THEN
    ALTER TABLE public.settlement_payments
      ADD CONSTRAINT settlement_payments_transaction_id_fkey
      FOREIGN KEY (transaction_id) REFERENCES public.transactions(id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'settlement_payments_journal_entry_id_fkey') THEN
    ALTER TABLE public.settlement_payments
      ADD CONSTRAINT settlement_payments_journal_entry_id_fkey
      FOREIGN KEY (journal_entry_id) REFERENCES public.journal_entries(id);
  END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS settlement_payments_transaction_id_uidx
  ON public.settlement_payments(transaction_id) WHERE transaction_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS settlement_payments_journal_entry_id_uidx
  ON public.settlement_payments(journal_entry_id) WHERE journal_entry_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS settlement_payments_request_id_uidx
  ON public.settlement_payments(request_id) WHERE request_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_settlement_payments_allocation_payment_type
  ON public.settlement_payments(allocation_id, payment_type);

CREATE OR REPLACE FUNCTION public.record_investor_settlement_payment(
  p_allocation_id uuid,
  p_account_id uuid,
  p_amount numeric,
  p_payment_date timestamptz,
  p_reference_number text,
  p_notes text,
  p_request_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_existing public.settlement_payments%ROWTYPE;
  v_allocation public.settlement_allocations%ROWTYPE;
  v_settlement public.project_settlements%ROWTYPE;
  v_cash public.accounts%ROWTYPE;
  v_equity_account_id uuid;
  v_transaction_id uuid;
  v_entry_id uuid;
  v_payment_id uuid;
  v_paid numeric(18,2);
  v_outstanding numeric(18,2);
  v_available numeric(18,2);
  v_description text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
  END IF;
  IF COALESCE(public.current_user_role(), '') <> 'owner' THEN
    RAISE EXCEPTION 'صرف مستحقات المستثمرين يحتاج صلاحية المالك';
  END IF;
  IF p_request_id IS NULL THEN
    RAISE EXCEPTION 'رقم طلب الدفع مطلوب لمنع تكرار الصرف';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'مبلغ الصرف يجب أن يكون أكبر من صفر';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('settlement-payment:' || p_request_id::text, 0));

  SELECT * INTO v_existing
  FROM public.settlement_payments
  WHERE request_id = p_request_id;
  IF FOUND THEN
    IF v_existing.allocation_id IS DISTINCT FROM p_allocation_id
       OR v_existing.account_id IS DISTINCT FROM p_account_id
       OR v_existing.amount IS DISTINCT FROM p_amount
       OR v_existing.payment_type IS DISTINCT FROM 'profit_payout'
    THEN
      RAISE EXCEPTION 'رقم طلب الدفع مستخدم لعملية مختلفة';
    END IF;
    RETURN v_existing.id;
  END IF;

  SELECT * INTO v_allocation
  FROM public.settlement_allocations
  WHERE id = p_allocation_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'توزيع الاستحقاق غير موجود';
  END IF;
  IF v_allocation.party_type <> 'investor' OR v_allocation.person_id IS NULL THEN
    RAISE EXCEPTION 'لا يمكن صرف استحقاق المالك من التسويات الدورية';
  END IF;

  SELECT * INTO v_settlement
  FROM public.project_settlements
  WHERE id = v_allocation.settlement_id
  FOR UPDATE;
  IF NOT FOUND OR v_settlement.status <> 'approved' THEN
    RAISE EXCEPTION 'يجب اعتماد التسوية قبل صرف مستحقات المستثمر';
  END IF;

  SELECT COALESCE(SUM(amount), 0)
  INTO v_paid
  FROM public.settlement_payments
  WHERE allocation_id = p_allocation_id
    AND payment_type = 'profit_payout';

  v_outstanding := GREATEST(v_allocation.net_payable - v_paid, 0);
  IF p_amount > v_outstanding THEN
    RAISE EXCEPTION 'مبلغ الصرف يتجاوز المتبقي للمستثمر. المتبقي: %', v_outstanding;
  END IF;

  SELECT * INTO v_cash
  FROM public.accounts
  WHERE id = p_account_id
  FOR UPDATE;
  IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN ('cash', 'bank') THEN
    RAISE EXCEPTION 'اختر خزينة أو حسابًا بنكيًا نشطًا';
  END IF;
  IF v_cash.currency <> 'EGP' THEN
    RAISE EXCEPTION 'صرف التسويات متاح حاليًا لحسابات الجنيه المصري فقط';
  END IF;
  IF v_cash.project_id IS NOT NULL AND v_cash.project_id <> v_settlement.project_id THEN
    RAISE EXCEPTION 'حساب الصرف مرتبط بمشروع آخر';
  END IF;
  IF v_cash.normal_balance <> 'debit' THEN
    RAISE EXCEPTION 'طبيعة حساب الصرف غير صحيحة';
  END IF;

  SELECT v_cash.opening_balance + COALESCE(SUM(jl.debit - jl.credit), 0)
  INTO v_available
  FROM public.journal_lines jl
  JOIN public.journal_entries je ON je.id = jl.journal_entry_id
  WHERE jl.account_id = v_cash.id
    AND je.status = 'posted';
  IF v_available < p_amount THEN
    RAISE EXCEPTION 'رصيد الحساب غير كافٍ. المتاح: %، المطلوب: %', v_available, p_amount;
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('investor-profit-distribution:' || v_settlement.project_id::text, 0));
  SELECT id INTO v_equity_account_id
  FROM public.accounts
  WHERE account_type = 'equity'
    AND project_id = v_settlement.project_id
    AND account_category = 'investor_profit_distribution'
    AND is_active = true
  ORDER BY created_at
  LIMIT 1
  FOR UPDATE;

  IF v_equity_account_id IS NULL THEN
    INSERT INTO public.accounts (
      account_name, account_type, project_id, currency, opening_balance, is_active, account_category
    )
    VALUES (
      'توزيعات أرباح المستثمرين - ' || (SELECT project_name FROM public.projects WHERE id = v_settlement.project_id),
      'equity', v_settlement.project_id, 'EGP', 0, true, 'investor_profit_distribution'
    )
    RETURNING id INTO v_equity_account_id;
  END IF;

  v_description := 'صرف أرباح مستحقة للمستثمر - التسوية ' || v_settlement.period_start::text || ' إلى ' || v_settlement.period_end::text;
  INSERT INTO public.transactions (
    transaction_type, amount, transaction_date, description, project_id, person_id, from_account_id, to_account_id
  )
  VALUES (
    'profit', p_amount, COALESCE(p_payment_date, now()), v_description,
    v_settlement.project_id, v_allocation.person_id, v_cash.id, v_equity_account_id
  )
  RETURNING id INTO v_transaction_id;

  INSERT INTO public.journal_entries (entry_date, description, status, transaction_id)
  VALUES (COALESCE(p_payment_date, now()), v_description, 'draft', v_transaction_id)
  RETURNING id INTO v_entry_id;

  INSERT INTO public.journal_lines (journal_entry_id, account_id, debit, credit, description)
  VALUES
    (v_entry_id, v_equity_account_id, p_amount, 0, 'توزيعات أرباح مستحقة مدفوعة للمستثمر'),
    (v_entry_id, v_cash.id, 0, p_amount, 'صرف نقدي للمستثمر');

  PERFORM public.post_journal_entry(v_entry_id);

  INSERT INTO public.settlement_payments (
    allocation_id, account_id, payment_type, amount, payment_date,
    reference_number, notes, transaction_id, journal_entry_id, request_id
  )
  VALUES (
    p_allocation_id, p_account_id, 'profit_payout', p_amount, COALESCE(p_payment_date, now()),
    NULLIF(btrim(p_reference_number), ''), NULLIF(btrim(p_notes), ''),
    v_transaction_id, v_entry_id, p_request_id
  )
  RETURNING id INTO v_payment_id;

  RETURN v_payment_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_investor_settlement_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_investor_settlement_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) TO authenticated;
