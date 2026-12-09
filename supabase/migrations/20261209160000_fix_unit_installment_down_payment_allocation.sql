CREATE OR REPLACE FUNCTION private.create_unit_installment_schedule(
  p_sale_id uuid,
  p_installment_count integer,
  p_first_due_date date
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
AS $function$
DECLARE
  v_sale public.unit_sales%ROWTYPE;
  v_paid numeric(18,2);
  v_remaining numeric(18,2);
  v_base_cents bigint;
  v_total_cents bigint;
  v_amount numeric(18,2);
  v_inst_id uuid;
  v_count integer := 0;
  i integer;
  v_due date;
BEGIN
  PERFORM private.require_financial_record_org('unit_sales', p_sale_id);
  IF auth.uid() IS NULL OR COALESCE(private.current_organization_membership_role(),'') NOT IN ('organization_owner','accountant') THEN
    RAISE EXCEPTION 'غير مصرح بإنشاء جدول أقساط';
  END IF;
  IF p_sale_id IS NULL OR p_first_due_date IS NULL OR p_installment_count IS NULL
     OR p_installment_count < 1 OR p_installment_count > 120 THEN
    RAISE EXCEPTION 'بيانات جدول الأقساط غير صحيحة';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('unit-installment-schedule:'||p_sale_id::text,0));
  SELECT * INTO v_sale FROM public.unit_sales WHERE id=p_sale_id AND status='active' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'عقد البيع غير موجود أو غير نشط'; END IF;

  IF EXISTS(SELECT 1 FROM public.unit_installments WHERE sale_id=p_sale_id) THEN
    RAISE EXCEPTION 'يوجد جدول أقساط لهذا العقد بالفعل';
  END IF;

  SELECT COALESCE(SUM(amount),0) INTO v_paid
  FROM public.unit_sale_receipts WHERE sale_id=p_sale_id AND status='completed';

  v_remaining := round(v_sale.sale_price-v_paid,2);
  IF v_remaining <= 0 THEN RAISE EXCEPTION 'لا يوجد رصيد متبقٍ لإنشاء أقساط'; END IF;

  v_total_cents := round(v_remaining*100)::bigint;
  v_base_cents := v_total_cents / p_installment_count;

  FOR i IN 1..p_installment_count LOOP
    v_due := (p_first_due_date + (i-1)*interval '1 month')::date;
    v_amount := CASE WHEN i=p_installment_count
      THEN (v_total_cents-v_base_cents*(p_installment_count-1))/100.0
      ELSE v_base_cents/100.0 END;
    INSERT INTO public.unit_installments(sale_id,installment_no,due_date,amount,description)
    VALUES(p_sale_id,i,v_due,v_amount,'قسط '||i||' من عقد '||left(p_sale_id::text,8))
    RETURNING id INTO v_inst_id;
    v_count := v_count+1;
  END LOOP;

  -- Receipts recorded before the schedule are down payments, not installment payments.
  -- Only receipts recorded after the schedule exists are allocated by the receipt trigger.
  RETURN v_count;
END;
$function$;

-- Remove erroneous allocations created by the old schedule function for receipts
-- that were recorded before the installment plan existed (down payments).
DELETE FROM public.unit_installment_allocations a
USING public.unit_installments i, public.unit_sale_receipts r
WHERE a.installment_id = i.id
  AND a.receipt_id = r.id
  AND r.sale_id = i.sale_id
  AND r.created_at < (
    SELECT MIN(i2.created_at)
    FROM public.unit_installments i2
    WHERE i2.sale_id = i.sale_id
  );
