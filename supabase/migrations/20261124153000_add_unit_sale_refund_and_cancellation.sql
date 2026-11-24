BEGIN;

-- Keep every historical sale, but allow only one active contract per unit.
ALTER TABLE public.unit_sales DROP CONSTRAINT IF EXISTS unit_sales_unit_id_key;
CREATE UNIQUE INDEX IF NOT EXISTS unit_sales_one_active_per_unit_uidx
  ON public.unit_sales(unit_id) WHERE status = 'active';

-- Immutable audit trail for full receipt refunds and sale cancellations.
CREATE TABLE IF NOT EXISTS public.unit_sale_refunds (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sale_id uuid NOT NULL,
  receipt_id uuid NOT NULL,
  account_id uuid NOT NULL,
  amount numeric(18,2) NOT NULL CHECK (amount > 0),
  refund_date timestamptz NOT NULL DEFAULT now(),
  notes text,
  request_id uuid NOT NULL UNIQUE,
  transaction_id uuid NOT NULL,
  reversal_journal_entry_id uuid NOT NULL,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  organization_id uuid NOT NULL,
  CONSTRAINT unit_sale_refunds_receipt_id_key UNIQUE(receipt_id),
  CONSTRAINT unit_sale_refunds_sale_fk FOREIGN KEY (organization_id, sale_id)
    REFERENCES public.unit_sales(organization_id, id) ON DELETE RESTRICT,
  CONSTRAINT unit_sale_refunds_receipt_fk FOREIGN KEY (organization_id, receipt_id)
    REFERENCES public.unit_sale_receipts(organization_id, id) ON DELETE RESTRICT,
  CONSTRAINT unit_sale_refunds_account_fk FOREIGN KEY (organization_id, account_id)
    REFERENCES public.accounts(organization_id, id) ON DELETE RESTRICT,
  CONSTRAINT unit_sale_refunds_transaction_fk FOREIGN KEY (organization_id, transaction_id)
    REFERENCES public.transactions(organization_id, id) ON DELETE RESTRICT,
  CONSTRAINT unit_sale_refunds_reversal_entry_fk FOREIGN KEY (organization_id, reversal_journal_entry_id)
    REFERENCES public.journal_entries(organization_id, id) ON DELETE RESTRICT,
  CONSTRAINT unit_sale_refunds_org_fk FOREIGN KEY (organization_id)
    REFERENCES public.organizations(id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS public.unit_sale_cancellations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sale_id uuid NOT NULL UNIQUE,
  reason text NOT NULL CHECK (length(btrim(reason)) >= 3),
  cancelled_at timestamptz NOT NULL DEFAULT now(),
  request_id uuid NOT NULL UNIQUE,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  organization_id uuid NOT NULL,
  CONSTRAINT unit_sale_cancellations_sale_fk FOREIGN KEY (organization_id, sale_id)
    REFERENCES public.unit_sales(organization_id, id) ON DELETE RESTRICT,
  CONSTRAINT unit_sale_cancellations_org_fk FOREIGN KEY (organization_id)
    REFERENCES public.organizations(id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS unit_sale_refunds_sale_id_idx ON public.unit_sale_refunds(sale_id);
CREATE INDEX IF NOT EXISTS unit_sale_cancellations_org_id_idx ON public.unit_sale_cancellations(organization_id);

ALTER TABLE public.unit_sale_refunds ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.unit_sale_cancellations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS unit_sale_refunds_tenant_read ON public.unit_sale_refunds;
CREATE POLICY unit_sale_refunds_tenant_read ON public.unit_sale_refunds
  FOR SELECT TO authenticated
  USING (organization_id = private.current_organization_id()
    AND private.has_active_financial_access(organization_id));

DROP POLICY IF EXISTS unit_sale_cancellations_tenant_read ON public.unit_sale_cancellations;
CREATE POLICY unit_sale_cancellations_tenant_read ON public.unit_sale_cancellations
  FOR SELECT TO authenticated
  USING (organization_id = private.current_organization_id()
    AND private.has_active_financial_access(organization_id));

REVOKE ALL ON public.unit_sale_refunds, public.unit_sale_cancellations FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.unit_sale_refunds, public.unit_sale_cancellations TO authenticated;

-- Direct status updates remain guarded; financial records must first be reversed.
CREATE OR REPLACE FUNCTION public.guard_unit_sale_lifecycle()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $function$
BEGIN
  IF COALESCE(public.current_user_role(),'') NOT IN ('owner','operator') THEN
    RAISE EXCEPTION 'غير مصرح بتغيير حالة عقد البيع';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'حذف عقود البيع ممنوع للحفاظ على السجل التاريخي. استخدم الإلغاء المنضبط بعد تسوية الحركات';
  END IF;

  IF OLD.status IS DISTINCT FROM NEW.status THEN
    IF OLD.status <> 'active' OR NEW.status <> 'cancelled' THEN
      RAISE EXCEPTION 'تغيير حالة عقد البيع غير مسموح بهذا المسار';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.unit_sale_receipts r
      WHERE r.sale_id = OLD.id AND r.status = 'completed'
    ) THEN
      RAISE EXCEPTION 'لا يمكن إلغاء العقد قبل رد أو عكس جميع التحصيلات';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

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
  v_receipt public.unit_sale_receipts%ROWTYPE;
  v_sale public.unit_sales%ROWTYPE;
  v_tx public.transactions%ROWTYPE;
  v_account public.accounts%ROWTYPE;
  v_existing public.unit_sale_refunds%ROWTYPE;
  v_cash_balance numeric(18,2);
  v_reversal_id uuid;
  v_refund_id uuid;
  v_org uuid;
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
    IF v_existing.receipt_id IS DISTINCT FROM p_receipt_id THEN
      RAISE EXCEPTION 'رقم الطلب مستخدم لرد مختلف';
    END IF;
    RETURN v_existing.id;
  END IF;

  SELECT * INTO v_receipt FROM public.unit_sale_receipts WHERE id = p_receipt_id FOR UPDATE;
  IF NOT FOUND OR v_receipt.status <> 'completed' THEN
    RAISE EXCEPTION 'إيصال التحصيل غير نشط أو سبق رده';
  END IF;
  IF COALESCE(v_receipt.reference_number,'') LIKE 'RESERVATION-%' THEN
    RAISE EXCEPTION 'هذه دفعة محولة من عربون حجز؛ سيتم عكسها تلقائيًا عند إلغاء عقد البيع';
  END IF;

  SELECT * INTO v_sale FROM public.unit_sales WHERE id = v_receipt.sale_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'عقد البيع غير نشط'; END IF;

  SELECT * INTO v_tx FROM public.transactions WHERE id = v_receipt.transaction_id FOR UPDATE;
  IF NOT FOUND OR v_tx.status <> 'active' OR v_tx.reversal_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'الحركة المالية الأصلية غير نشطة أو سبق عكسها';
  END IF;
  IF v_tx.transaction_type <> 'income' OR v_tx.to_account_id IS DISTINCT FROM v_receipt.account_id OR v_tx.from_account_id IS NULL THEN
    RAISE EXCEPTION 'الحركة الأصلية لا تطابق إيصال التحصيل';
  END IF;

  SELECT * INTO v_account FROM public.accounts WHERE id = v_receipt.account_id FOR UPDATE;
  IF NOT FOUND OR NOT v_account.is_active OR v_account.account_type NOT IN ('cash','bank')
     OR v_account.currency <> 'EGP' THEN
    RAISE EXCEPTION 'حساب التحصيل الأصلي ليس خزينة أو بنكًا نشطًا بالجنيه المصري';
  END IF;

  SELECT v_account.opening_balance + COALESCE(SUM(jl.debit - jl.credit),0)
    INTO v_cash_balance
  FROM public.journal_lines jl
  JOIN public.journal_entries je ON je.id = jl.journal_entry_id
  WHERE jl.account_id = v_account.id AND je.status = 'posted';
  IF v_cash_balance < v_receipt.amount THEN
    RAISE EXCEPTION 'رصيد الخزينة أو البنك الأصلي غير كافٍ لرد كامل الإيصال. الرصيد الحالي: %', v_cash_balance;
  END IF;

  v_reason := 'رد كامل لتحصيل بيع الوحدة - إيصال ' || left(v_receipt.id::text,8)
    || COALESCE(' - ' || nullif(btrim(p_notes),''),'');
  v_reversal_id := public.reverse_transaction_journal(v_tx.id, v_reason);

  UPDATE public.transactions
  SET status = 'cancelled'
  WHERE id = v_tx.id AND status = 'active';

  UPDATE public.unit_sale_receipts
  SET status = 'reversed'
  WHERE id = v_receipt.id AND status = 'completed';

  v_org := v_sale.organization_id;
  INSERT INTO public.unit_sale_refunds(
    sale_id, receipt_id, account_id, amount, refund_date, notes,
    request_id, transaction_id, reversal_journal_entry_id, created_by, organization_id
  ) VALUES (
    v_sale.id, v_receipt.id, v_receipt.account_id, v_receipt.amount,
    COALESCE(p_refund_date,now()), nullif(btrim(p_notes),''), p_request_id,
    v_tx.id, v_reversal_id, auth.uid(), v_org
  ) RETURNING id INTO v_refund_id;

  INSERT INTO public.transaction_audit_log(
    transaction_id, action, old_data, new_data, reason, performed_by
  ) VALUES (
    v_tx.id, 'cancelled', to_jsonb(v_tx),
    jsonb_build_object('status','cancelled','reversal_journal_entry_id',v_reversal_id),
    v_reason, auth.uid()
  );

  RETURN v_refund_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_unit_sale_refund(
  p_receipt_id uuid, p_refund_date timestamptz, p_notes text, p_request_id uuid
) RETURNS uuid
LANGUAGE sql
SET search_path = public, private, pg_temp
AS $function$
  SELECT private.record_unit_sale_refund(p_receipt_id,p_refund_date,p_notes,p_request_id);
$function$;

CREATE OR REPLACE FUNCTION private.cancel_unit_sale(
  p_sale_id uuid,
  p_reason text,
  p_request_id uuid
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, private, pg_temp
AS $function$
DECLARE
  v_sale public.unit_sales%ROWTYPE;
  v_receipt public.unit_sale_receipts%ROWTYPE;
  v_tx public.transactions%ROWTYPE;
  v_existing public.unit_sale_cancellations%ROWTYPE;
  v_reversal_id uuid;
  v_cancel_id uuid;
  v_org uuid;
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'') NOT IN ('owner','operator') THEN
    RAISE EXCEPTION 'غير مصرح بإلغاء عقد بيع الوحدة';
  END IF;
  IF p_sale_id IS NULL OR p_request_id IS NULL OR p_reason IS NULL OR length(btrim(p_reason)) < 3 THEN
    RAISE EXCEPTION 'يجب تحديد عقد البيع وسبب واضح ورقم طلب';
  END IF;
  PERFORM private.require_financial_record_org('unit_sales',p_sale_id);
  PERFORM pg_advisory_xact_lock(hashtextextended('unit-sale-cancel:' || p_sale_id::text,0));

  SELECT * INTO v_existing FROM public.unit_sale_cancellations WHERE sale_id=p_sale_id;
  IF FOUND THEN RETURN v_existing.id; END IF;

  SELECT * INTO v_sale FROM public.unit_sales WHERE id=p_sale_id FOR UPDATE;
  IF NOT FOUND OR v_sale.status <> 'active' THEN RAISE EXCEPTION 'عقد البيع غير موجود أو غير نشط'; END IF;

  -- Reverse non-cash deposit applications back to the reservation liability.
  FOR v_receipt IN
    SELECT r.* FROM public.unit_sale_receipts r
    WHERE r.sale_id=p_sale_id AND r.status='completed'
      AND COALESCE(r.reference_number,'') LIKE 'RESERVATION-%'
    ORDER BY r.receipt_date,r.id FOR UPDATE
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM public.unit_reservation_deposit_applications a
      WHERE a.sale_id=p_sale_id AND a.receipt_id=v_receipt.id
    ) THEN
      RAISE EXCEPTION 'دفعة العربون المحولة لا تحتوي على سجل تسوية مرتبط؛ راجع الدعم قبل الإلغاء';
    END IF;
    SELECT * INTO v_tx FROM public.transactions WHERE id=v_receipt.transaction_id FOR UPDATE;
    IF NOT FOUND OR v_tx.status <> 'active' OR v_tx.reversal_journal_entry_id IS NOT NULL THEN
      RAISE EXCEPTION 'حركة تحويل العربون غير نشطة أو سبق عكسها';
    END IF;
    v_reversal_id := public.reverse_transaction_journal(v_tx.id,'عكس تحويل عربون بسبب إلغاء عقد بيع الوحدة');
    UPDATE public.transactions SET status='cancelled' WHERE id=v_tx.id AND status='active';
    UPDATE public.unit_sale_receipts SET status='reversed' WHERE id=v_receipt.id AND status='completed';
    INSERT INTO public.transaction_audit_log(
      transaction_id,action,old_data,new_data,reason,performed_by
    ) VALUES (
      v_tx.id,'cancelled',to_jsonb(v_tx),
      jsonb_build_object('status','cancelled','reversal_journal_entry_id',v_reversal_id),
      'عكس تحويل عربون بسبب إلغاء عقد بيع الوحدة',auth.uid()
    );
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM public.unit_sale_receipts r
    WHERE r.sale_id=p_sale_id AND r.status='completed'
  ) THEN
    RAISE EXCEPTION 'يجب رد كل إيصالات التحصيل النقدي بالكامل قبل إلغاء البيع';
  END IF;

  -- Restore the reservation, if this sale originated from one.
  UPDATE public.unit_reservations r
  SET status='active',updated_at=now()
  WHERE r.unit_id=v_sale.unit_id AND r.status='converted';

  UPDATE public.unit_sales SET status='cancelled' WHERE id=p_sale_id AND status='active';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر تغيير حالة عقد البيع'; END IF;

  -- Sale-status trigger sets the unit to available. Restore reserved state if
  -- a prior reservation was reactivated above.
  UPDATE public.project_units u
  SET status = CASE WHEN EXISTS (
    SELECT 1 FROM public.unit_reservations r WHERE r.unit_id=u.id AND r.status='active'
  ) THEN 'reserved' ELSE 'available' END,
  updated_at=now()
  WHERE u.id=v_sale.unit_id AND u.status <> 'delivered';

  v_org := v_sale.organization_id;
  INSERT INTO public.unit_sale_cancellations(
    sale_id,reason,request_id,created_by,organization_id
  ) VALUES (p_sale_id,btrim(p_reason),p_request_id,auth.uid(),v_org)
  RETURNING id INTO v_cancel_id;

  RETURN v_cancel_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.cancel_unit_sale(
  p_sale_id uuid, p_reason text, p_request_id uuid
) RETURNS uuid
LANGUAGE sql
SET search_path = public, private, pg_temp
AS $function$
  SELECT private.cancel_unit_sale(p_sale_id,p_reason,p_request_id);
$function$;

REVOKE ALL ON FUNCTION private.record_unit_sale_refund(uuid,timestamptz,text,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.cancel_unit_sale(uuid,text,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_unit_sale_refund(uuid,timestamptz,text,uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cancel_unit_sale(uuid,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_unit_sale_refund(uuid,timestamptz,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_unit_sale(uuid,text,uuid) TO authenticated;

COMMIT;