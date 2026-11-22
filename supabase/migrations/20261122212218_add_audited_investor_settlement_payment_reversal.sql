ALTER TABLE public.settlement_payments
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'completed',
  ADD COLUMN IF NOT EXISTS reversal_journal_entry_id uuid,
  ADD COLUMN IF NOT EXISTS reversed_at timestamptz,
  ADD COLUMN IF NOT EXISTS reversed_by uuid,
  ADD COLUMN IF NOT EXISTS reversal_reason text;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='settlement_payments_status_check') THEN
    ALTER TABLE public.settlement_payments
      ADD CONSTRAINT settlement_payments_status_check CHECK (status IN ('completed','reversed'));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='settlement_payments_reversal_entry_fkey') THEN
    ALTER TABLE public.settlement_payments
      ADD CONSTRAINT settlement_payments_reversal_entry_fkey
      FOREIGN KEY (reversal_journal_entry_id) REFERENCES public.journal_entries(id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='settlement_payments_reversed_by_fkey') THEN
    ALTER TABLE public.settlement_payments
      ADD CONSTRAINT settlement_payments_reversed_by_fkey
      FOREIGN KEY (reversed_by) REFERENCES auth.users(id);
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.reverse_investor_settlement_payment(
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

  RETURN v_reversal_entry_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.reverse_investor_settlement_payment(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reverse_investor_settlement_payment(uuid,text) TO authenticated;
