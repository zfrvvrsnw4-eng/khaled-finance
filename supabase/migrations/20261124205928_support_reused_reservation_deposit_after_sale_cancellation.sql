BEGIN;

-- A reservation deposit may be applied again after a previous sale is cancelled.
-- Keep each application immutable and record its reversal in a separate ledger.
CREATE TABLE IF NOT EXISTS public.unit_reservation_deposit_application_reversals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id uuid NOT NULL UNIQUE,
  amount numeric(18,2) NOT NULL CHECK (amount > 0),
  reversal_journal_entry_id uuid NOT NULL,
  request_id uuid NOT NULL UNIQUE,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  organization_id uuid NOT NULL,
  CONSTRAINT unit_reservation_app_reversals_application_fk
    FOREIGN KEY (organization_id, application_id)
    REFERENCES public.unit_reservation_deposit_applications(organization_id,id) ON DELETE RESTRICT,
  CONSTRAINT unit_reservation_app_reversals_journal_fk
    FOREIGN KEY (organization_id, reversal_journal_entry_id)
    REFERENCES public.journal_entries(organization_id,id) ON DELETE RESTRICT,
  CONSTRAINT unit_reservation_app_reversals_org_fk
    FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT
);

ALTER TABLE public.unit_reservation_deposit_applications
  DROP CONSTRAINT IF EXISTS unit_reservation_deposit_applications_deposit_id_key,
  DROP CONSTRAINT IF EXISTS unit_reservation_deposit_applications_receipt_id_key,
  DROP CONSTRAINT IF EXISTS unit_reservation_deposit_applications_transaction_id_key;

CREATE INDEX IF NOT EXISTS unit_reservation_deposit_applications_deposit_id_idx
  ON public.unit_reservation_deposit_applications(deposit_id);
CREATE INDEX IF NOT EXISTS unit_reservation_deposit_app_reversal_org_app_idx
  ON public.unit_reservation_deposit_application_reversals(organization_id,application_id);
CREATE INDEX IF NOT EXISTS unit_reservation_deposit_app_reversal_org_journal_idx
  ON public.unit_reservation_deposit_application_reversals(organization_id,reversal_journal_entry_id);

ALTER TABLE public.unit_reservation_deposit_application_reversals ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS unit_reservation_app_reversals_tenant_read
  ON public.unit_reservation_deposit_application_reversals;
CREATE POLICY unit_reservation_app_reversals_tenant_read
  ON public.unit_reservation_deposit_application_reversals
  FOR SELECT TO authenticated
  USING (organization_id=private.current_organization_id()
    AND private.has_active_financial_access(organization_id));
REVOKE ALL ON public.unit_reservation_deposit_application_reversals FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.unit_reservation_deposit_application_reversals TO authenticated;

-- Reservation conversion checks only the net applications that have not been reversed.
CREATE OR REPLACE FUNCTION public.prevent_unsettled_unit_reservation_transition()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_deposited numeric(18,2);
  v_refunded numeric(18,2);
  v_applied numeric(18,2);
BEGIN
  IF OLD.status='active' AND NEW.status='cancelled' THEN
    SELECT
      COALESCE((SELECT SUM(d.amount) FROM public.unit_reservation_deposits d WHERE d.reservation_id=OLD.id),0),
      COALESCE((SELECT SUM(r.amount) FROM public.unit_reservation_deposit_refunds r
        JOIN public.unit_reservation_deposits d ON d.id=r.deposit_id WHERE d.reservation_id=OLD.id),0)
    INTO v_deposited,v_refunded;
    IF v_refunded < v_deposited THEN
      RAISE EXCEPTION 'لا يمكن إلغاء الحجز قبل رد كامل العربون المحصل. المحصل: %، المردود: %',v_deposited,v_refunded;
    END IF;
  END IF;

  IF OLD.status='active' AND NEW.status='converted' THEN
    SELECT
      COALESCE((SELECT SUM(d.amount) FROM public.unit_reservation_deposits d WHERE d.reservation_id=OLD.id),0),
      COALESCE((SELECT SUM(r.amount) FROM public.unit_reservation_deposit_refunds r
        JOIN public.unit_reservation_deposits d ON d.id=r.deposit_id WHERE d.reservation_id=OLD.id),0),
      COALESCE((SELECT SUM(a.amount-COALESCE(x.amount,0))
        FROM public.unit_reservation_deposit_applications a
        JOIN public.unit_reservation_deposits d ON d.id=a.deposit_id
        LEFT JOIN public.unit_reservation_deposit_application_reversals x ON x.application_id=a.id
        WHERE d.reservation_id=OLD.id),0)
    INTO v_deposited,v_refunded,v_applied;
    IF v_applied <> v_deposited-v_refunded THEN
      RAISE EXCEPTION 'لا يمكن تحويل الحجز إلى بيع قبل ترحيل صافي العربون بالكامل على عقد البيع. الصافي: %، المرحل: %',v_deposited-v_refunded,v_applied;
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

-- Re-apply only the deposit amount not already applied net of reversals.
CREATE OR REPLACE FUNCTION public.convert_active_reservations_on_unit_sale()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_res public.unit_reservations%ROWTYPE;
  v_unit public.project_units%ROWTYPE;
  v_deposit public.unit_reservation_deposits%ROWTYPE;
  v_liability public.accounts%ROWTYPE;
  v_revenue public.accounts%ROWTYPE;
  v_refunded numeric(18,2);
  v_previously_applied numeric(18,2);
  v_apply numeric(18,2);
  v_total_applied numeric(18,2):=0;
  v_existing_receipts numeric(18,2):=0;
  v_liability_balance numeric(18,2);
  v_tx uuid;
  v_entry uuid;
  v_receipt uuid;
  v_request uuid;
  v_description text;
BEGIN
  IF NEW.status<>'active' OR (TG_OP<>'INSERT' AND OLD.status IS NOT DISTINCT FROM NEW.status) THEN
    RETURN NEW;
  END IF;
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'') NOT IN ('owner','operator') THEN
    RAISE EXCEPTION 'غير مصرح بتحويل الحجز إلى عقد بيع';
  END IF;

  SELECT * INTO v_res FROM public.unit_reservations
  WHERE unit_id=NEW.unit_id AND status='active' FOR UPDATE;
  IF NOT FOUND THEN RETURN NEW; END IF;

  SELECT * INTO v_unit FROM public.project_units WHERE id=NEW.unit_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'الوحدة المرتبطة بعقد البيع غير موجودة'; END IF;

  SELECT COALESCE(SUM(r.amount),0) INTO v_existing_receipts
  FROM public.unit_sale_receipts r WHERE r.sale_id=NEW.id AND r.status='completed';

  FOR v_deposit IN
    SELECT * FROM public.unit_reservation_deposits
    WHERE reservation_id=v_res.id ORDER BY receipt_date,id FOR UPDATE
  LOOP
    SELECT COALESCE(SUM(x.amount),0) INTO v_refunded
    FROM public.unit_reservation_deposit_refunds x WHERE x.deposit_id=v_deposit.id;

    SELECT COALESCE(SUM(a.amount-COALESCE(x.amount,0)),0) INTO v_previously_applied
    FROM public.unit_reservation_deposit_applications a
    LEFT JOIN public.unit_reservation_deposit_application_reversals x ON x.application_id=a.id
    WHERE a.deposit_id=v_deposit.id;

    v_apply:=GREATEST(v_deposit.amount-v_refunded-v_previously_applied,0);
    IF v_apply<=0 THEN CONTINUE; END IF;

    v_total_applied:=v_total_applied+v_apply;
    IF v_total_applied+v_existing_receipts>NEW.sale_price THEN
      RAISE EXCEPTION 'صافي العربون بعد الاستردادات أكبر من قيمة عقد البيع. يجب رد الفرق قبل تسجيل البيع';
    END IF;

    SELECT * INTO v_liability FROM public.accounts
    WHERE id=v_deposit.liability_account_id AND is_active FOR UPDATE;
    IF NOT FOUND OR v_liability.account_type<>'liability' OR v_liability.normal_balance<>'credit'
       OR v_liability.project_id IS DISTINCT FROM v_unit.project_id OR v_liability.currency<>'EGP' THEN
      RAISE EXCEPTION 'حساب التزام العربون غير صالح أو غير نشط';
    END IF;

    SELECT v_liability.opening_balance+COALESCE(SUM(jl.credit-jl.debit),0)
    INTO v_liability_balance
    FROM public.journal_lines jl JOIN public.journal_entries je ON je.id=jl.journal_entry_id
    WHERE jl.account_id=v_liability.id AND je.status='posted';
    IF v_liability_balance<v_apply THEN
      RAISE EXCEPTION 'رصيد التزام العربون غير كافٍ لترحيله إلى عقد البيع';
    END IF;

    SELECT * INTO v_revenue FROM public.accounts
    WHERE project_id=v_unit.project_id AND account_type='revenue' AND normal_balance='credit'
      AND currency='EGP' AND is_active
      AND account_name NOT ILIKE '%test%' AND account_name NOT ILIKE '%تجريب%'
    ORDER BY created_at LIMIT 1 FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'أنشئ حساب إيرادات نشطًا للمشروع قبل تحويل العربون إلى دفعة بيع';
    END IF;

    v_description:='ترحيل عربون حجز إلى دفعة بيع الوحدة '||v_unit.unit_code||' - '||v_res.customer_name;
    v_request:=gen_random_uuid();
    INSERT INTO public.transactions(transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,request_id)
    VALUES('transfer',v_apply,now(),v_description,v_unit.project_id,NULL,v_liability.id,v_revenue.id,v_request)
    RETURNING id INTO v_tx;

    INSERT INTO public.journal_entries(entry_date,description,status,transaction_id)
    VALUES(now(),v_description,'draft',v_tx) RETURNING id INTO v_entry;
    INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description)
    VALUES(v_entry,v_liability.id,v_apply,0,v_description),(v_entry,v_revenue.id,0,v_apply,v_description);
    UPDATE public.journal_entries SET status='posted' WHERE id=v_entry AND status='draft';
    IF NOT FOUND THEN RAISE EXCEPTION 'فشل ترحيل قيد تسوية العربون'; END IF;

    INSERT INTO public.unit_sale_receipts(sale_id,account_id,amount,receipt_date,reference_number,notes,request_id,transaction_id,status)
    VALUES(NEW.id,v_deposit.account_id,v_apply,now(),'RESERVATION-'||v_res.id::text,
      'دفعة محولة من عربون الحجز',gen_random_uuid(),v_tx,'completed')
    RETURNING id INTO v_receipt;

    INSERT INTO public.unit_reservation_deposit_applications(deposit_id,sale_id,amount,receipt_id,transaction_id)
    VALUES(v_deposit.id,NEW.id,v_apply,v_receipt,v_tx);
  END LOOP;

  UPDATE public.unit_reservations SET status='converted',updated_at=now()
  WHERE id=v_res.id AND status='active';
  RETURN NEW;
END;
$function$;

-- Cancellation reverses the transfer applications and records the reversal,
-- allowing the same reservation deposit to be used again without deleting history.
CREATE OR REPLACE FUNCTION private.cancel_unit_sale(
  p_sale_id uuid,p_reason text,p_request_id uuid
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, private, pg_temp
AS $function$
DECLARE
  v_sale public.unit_sales%ROWTYPE;
  v_application public.unit_reservation_deposit_applications%ROWTYPE;
  v_receipt public.unit_sale_receipts%ROWTYPE;
  v_tx public.transactions%ROWTYPE;
  v_existing public.unit_sale_cancellations%ROWTYPE;
  v_reversal_id uuid;
  v_cancel_id uuid;
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'') NOT IN ('owner','operator') THEN
    RAISE EXCEPTION 'غير مصرح بإلغاء عقد بيع الوحدة';
  END IF;
  IF p_sale_id IS NULL OR p_request_id IS NULL OR p_reason IS NULL OR length(btrim(p_reason))<3 THEN
    RAISE EXCEPTION 'يجب تحديد عقد البيع وسبب واضح ورقم طلب';
  END IF;
  PERFORM private.require_financial_record_org('unit_sales',p_sale_id);
  PERFORM pg_advisory_xact_lock(hashtextextended('unit-sale-cancel:'||p_sale_id::text,0));

  SELECT * INTO v_existing FROM public.unit_sale_cancellations WHERE sale_id=p_sale_id;
  IF FOUND THEN RETURN v_existing.id; END IF;

  SELECT * INTO v_sale FROM public.unit_sales WHERE id=p_sale_id FOR UPDATE;
  IF NOT FOUND OR v_sale.status<>'active' THEN
    RAISE EXCEPTION 'عقد البيع غير موجود أو غير نشط';
  END IF;

  FOR v_application IN
    SELECT a.* FROM public.unit_reservation_deposit_applications a
    WHERE a.sale_id=p_sale_id
      AND NOT EXISTS (SELECT 1 FROM public.unit_reservation_deposit_application_reversals x WHERE x.application_id=a.id)
    ORDER BY a.created_at,a.id FOR UPDATE
  LOOP
    SELECT * INTO v_tx FROM public.transactions WHERE id=v_application.transaction_id FOR UPDATE;
    IF NOT FOUND OR v_tx.status<>'active' OR v_tx.reversal_journal_entry_id IS NOT NULL THEN
      RAISE EXCEPTION 'حركة تحويل العربون غير نشطة أو سبق عكسها؛ راجع السجل المالي';
    END IF;

    v_reversal_id:=public.reverse_transaction_journal(v_tx.id,'عكس تحويل عربون بسبب إلغاء عقد بيع الوحدة');
    UPDATE public.transactions SET status='cancelled' WHERE id=v_tx.id AND status='active';

    INSERT INTO public.unit_reservation_deposit_application_reversals(
      application_id,amount,reversal_journal_entry_id,request_id,created_by,organization_id
    ) VALUES (
      v_application.id,v_application.amount,v_reversal_id,gen_random_uuid(),auth.uid(),v_sale.organization_id
    );

    UPDATE public.unit_sale_receipts SET status='reversed'
    WHERE id=v_application.receipt_id AND status='completed';

    INSERT INTO public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by)
    VALUES(v_tx.id,'cancelled',to_jsonb(v_tx),
      jsonb_build_object('status','cancelled','reversal_journal_entry_id',v_reversal_id),
      'عكس تحويل عربون بسبب إلغاء عقد بيع الوحدة',auth.uid());
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM public.unit_sale_receipts r
    WHERE r.sale_id=p_sale_id AND r.status='completed'
  ) THEN
    RAISE EXCEPTION 'يجب رد كل إيصالات التحصيل النقدي بالكامل قبل إلغاء البيع';
  END IF;

  UPDATE public.unit_reservations SET status='active',updated_at=now()
  WHERE unit_id=v_sale.unit_id AND status='converted';

  UPDATE public.unit_sales SET status='cancelled' WHERE id=p_sale_id AND status='active';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر تغيير حالة عقد البيع'; END IF;

  UPDATE public.project_units u
  SET status=CASE WHEN EXISTS (
    SELECT 1 FROM public.unit_reservations r WHERE r.unit_id=u.id AND r.status='active'
  ) THEN 'reserved' ELSE 'available' END,updated_at=now()
  WHERE u.id=v_sale.unit_id AND u.status<>'delivered';

  INSERT INTO public.unit_sale_cancellations(sale_id,reason,request_id,created_by,organization_id)
  VALUES(p_sale_id,btrim(p_reason),p_request_id,auth.uid(),v_sale.organization_id)
  RETURNING id INTO v_cancel_id;
  RETURN v_cancel_id;
END;
$function$;

-- Keep the original application event visible as history and add its reversal event.
CREATE OR REPLACE VIEW public.unit_customer_statement
WITH (security_invoker = true)
AS
SELECT
  event_id,source_type,source_id,project_id,unit_id,sale_id,reservation_id,
  event_date,event_type,direction,amount,paid_amount,remaining_amount,
  description,account_name,status,buyer_name,buyer_phone,unit_code,installment_no,due_date
FROM public.unit_customer_statement_events
WHERE source_type <> 'reservation_application'
  AND (source_type <> 'sale_receipt' OR status='completed')
  AND NOT (source_type='sale_contract' AND status='cancelled')
UNION ALL
SELECT
  'sale_refund:'||f.id::text,'sale_refund',f.id,u.project_id,u.id,s.id,NULL::uuid,
  f.refund_date,'رد تحصيل بيع وحدة','out',f.amount,0::numeric(18,2),f.amount,
  COALESCE(f.notes,'رد كامل لإيصال تحصيل بيع الوحدة'),a.account_name,'completed',
  s.buyer_name,s.buyer_phone,u.unit_code,NULL::integer,NULL::date
FROM public.unit_sale_refunds f
JOIN public.unit_sales s ON s.id=f.sale_id
JOIN public.project_units u ON u.id=s.unit_id
LEFT JOIN public.accounts a ON a.id=f.account_id
UNION ALL
SELECT
  'reservation_application_reversal:'||x.id::text,
  'reservation_application_reversal',x.id,u.project_id,u.id,s.id,r.id,
  x.created_at,'عكس تسوية عربون الحجز عند إلغاء البيع','noncash',x.amount,
  0::numeric(18,2),0::numeric(18,2),
  'إعادة مبلغ العربون إلى رصيد الحجز بعد إلغاء عقد البيع',NULL::text,'completed',
  s.buyer_name,s.buyer_phone,u.unit_code,NULL::integer,NULL::date
FROM public.unit_reservation_deposit_application_reversals x
JOIN public.unit_reservation_deposit_applications ap ON ap.id=x.application_id
JOIN public.unit_sales s ON s.id=ap.sale_id
JOIN public.project_units u ON u.id=s.unit_id
JOIN public.unit_reservation_deposits d ON d.id=ap.deposit_id
JOIN public.unit_reservations r ON r.id=d.reservation_id
UNION ALL
SELECT
  'sale_cancel:'||c.id::text,'sale_cancellation',c.id,u.project_id,u.id,s.id,NULL::uuid,
  c.cancelled_at,'إلغاء عقد بيع وحدة','memo',0::numeric(18,2),
  0::numeric(18,2),0::numeric(18,2),c.reason,NULL::text,'cancelled',
  s.buyer_name,s.buyer_phone,u.unit_code,NULL::integer,NULL::date
FROM public.unit_sale_cancellations c
JOIN public.unit_sales s ON s.id=c.sale_id
JOIN public.project_units u ON u.id=s.unit_id;

REVOKE ALL ON FUNCTION private.cancel_unit_sale(uuid,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.cancel_unit_sale(uuid,text,uuid) TO authenticated;

COMMIT;