-- Harden real-estate receipt allocation and reservation conversion against cross-organization joins.
BEGIN;
-- This migration is intended for Development/CI validation first. Do not apply to Production
-- until the documented production-preserving migration rehearsal is complete.

CREATE OR REPLACE FUNCTION public.allocate_unit_receipt_to_installments()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
AS $function$
DECLARE
  v_remaining numeric(18,2);
  v_inst record;
  v_alloc numeric(18,2);
  v_sale_org uuid;
BEGIN
  IF NEW.status <> 'completed' THEN
    RETURN NEW;
  END IF;

  PERFORM private.require_financial_record_org('unit_sale_receipts', NEW.id);
  SELECT organization_id
    INTO v_sale_org
    FROM public.unit_sales
   WHERE id = NEW.sale_id;

  IF NOT FOUND OR v_sale_org IS DISTINCT FROM NEW.organization_id THEN
    RAISE EXCEPTION 'إيصال التحصيل وعقد البيع لا يتبعان المؤسسة نفسها'
      USING ERRCODE = '42501';
  END IF;

  PERFORM private.require_financial_record_org('unit_sales', NEW.sale_id);

  v_remaining := NEW.amount;

  FOR v_inst IN
    SELECT i.id,
           i.amount - COALESCE((
             SELECT SUM(a.amount)
               FROM public.unit_installment_allocations a
              WHERE a.installment_id = i.id
                AND a.organization_id = NEW.organization_id
           ), 0) AS balance
      FROM public.unit_installments i
     WHERE i.sale_id = NEW.sale_id
       AND i.organization_id = NEW.organization_id
       AND i.amount > COALESCE((
         SELECT SUM(a.amount)
           FROM public.unit_installment_allocations a
          WHERE a.installment_id = i.id
            AND a.organization_id = NEW.organization_id
       ), 0)
     ORDER BY i.due_date, i.installment_no
     FOR UPDATE OF i
  LOOP
    EXIT WHEN v_remaining <= 0;
    v_alloc := LEAST(v_remaining, v_inst.balance);
    INSERT INTO public.unit_installment_allocations
      (installment_id, receipt_id, amount, organization_id)
    VALUES
      (v_inst.id, NEW.id, v_alloc, NEW.organization_id);
    v_remaining := v_remaining - v_alloc;
  END LOOP;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.convert_active_reservations_on_unit_sale()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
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
  v_total_applied numeric(18,2) := 0;
  v_existing_receipts numeric(18,2) := 0;
  v_liability_balance numeric(18,2);
  v_tx uuid;
  v_entry uuid;
  v_receipt uuid;
  v_request uuid;
  v_description text;
BEGIN
  IF NEW.status <> 'active'
     OR (TG_OP <> 'INSERT' AND OLD.status IS NOT DISTINCT FROM NEW.status) THEN
    RETURN NEW;
  END IF;

  IF auth.uid() IS NULL
     OR COALESCE(public.current_user_role(), '') NOT IN ('owner', 'operator') THEN
    RAISE EXCEPTION 'غير مصرح بتحويل الحجز إلى عقد بيع'
      USING ERRCODE = '42501';
  END IF;

  PERFORM private.require_financial_record_org('unit_sales', NEW.id);
  PERFORM private.require_financial_record_org('project_units', NEW.unit_id);

  SELECT *
    INTO v_unit
    FROM public.project_units
   WHERE id = NEW.unit_id
     AND organization_id = NEW.organization_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'الوحدة المرتبطة بعقد البيع غير موجودة داخل المؤسسة الحالية'
      USING ERRCODE = '42501';
  END IF;

  SELECT *
    INTO v_res
    FROM public.unit_reservations
   WHERE unit_id = NEW.unit_id
     AND organization_id = NEW.organization_id
     AND status = 'active'
   FOR UPDATE;

  IF NOT FOUND THEN
    RETURN NEW;
  END IF;

  PERFORM private.require_financial_record_org('unit_reservations', v_res.id);

  IF lower(btrim(NEW.buyer_name)) IS DISTINCT FROM lower(btrim(v_res.customer_name)) THEN
    RAISE EXCEPTION 'الوحدة محجوزة باسم %؛ لا يمكن تحويل عربون هذا الحجز إلى عقد باسم مشتري آخر. ألغِ الحجز ورد العربون أولًا',
      v_res.customer_name;
  END IF;

  SELECT COALESCE(SUM(r.amount), 0)
    INTO v_existing_receipts
    FROM public.unit_sale_receipts r
   WHERE r.sale_id = NEW.id
     AND r.organization_id = NEW.organization_id
     AND r.status = 'completed';

  FOR v_deposit IN
    SELECT *
      FROM public.unit_reservation_deposits
     WHERE reservation_id = v_res.id
       AND organization_id = NEW.organization_id
     ORDER BY receipt_date, id
     FOR UPDATE
  LOOP
    PERFORM private.require_financial_record_org('unit_reservation_deposits', v_deposit.id);
    PERFORM private.require_financial_record_org('accounts', v_deposit.liability_account_id);
    PERFORM private.require_financial_record_org('accounts', v_deposit.account_id);

    SELECT COALESCE(SUM(x.amount), 0)
      INTO v_refunded
      FROM public.unit_reservation_deposit_refunds x
     WHERE x.deposit_id = v_deposit.id
       AND x.organization_id = NEW.organization_id;

    SELECT COALESCE(SUM(a.amount - COALESCE(x.amount, 0)), 0)
      INTO v_previously_applied
      FROM public.unit_reservation_deposit_applications a
      LEFT JOIN public.unit_reservation_deposit_application_reversals x
        ON x.application_id = a.id
       AND x.organization_id = NEW.organization_id
     WHERE a.deposit_id = v_deposit.id
       AND a.organization_id = NEW.organization_id;

    v_apply := GREATEST(v_deposit.amount - v_refunded - v_previously_applied, 0);

    IF v_apply <= 0 THEN
      CONTINUE;
    END IF;

    v_total_applied := v_total_applied + v_apply;

    IF v_total_applied + v_existing_receipts > NEW.sale_price THEN
      RAISE EXCEPTION 'صافي العربون بعد الاستردادات أكبر من قيمة عقد البيع. يجب رد الفرق قبل تسجيل البيع';
    END IF;

    SELECT *
      INTO v_liability
      FROM public.accounts
     WHERE id = v_deposit.liability_account_id
       AND organization_id = NEW.organization_id
       AND is_active
     FOR UPDATE;

    IF NOT FOUND
       OR v_liability.account_type <> 'liability'
       OR v_liability.normal_balance <> 'credit'
       OR v_liability.project_id IS DISTINCT FROM v_unit.project_id
       OR v_liability.currency <> 'EGP' THEN
      RAISE EXCEPTION 'حساب التزام العربون غير صالح أو غير نشط';
    END IF;

    SELECT v_liability.opening_balance + COALESCE(SUM(jl.credit - jl.debit), 0)
      INTO v_liability_balance
      FROM public.journal_lines jl
      JOIN public.journal_entries je
        ON je.id = jl.journal_entry_id
       AND je.organization_id = NEW.organization_id
     WHERE jl.account_id = v_liability.id
       AND jl.organization_id = NEW.organization_id
       AND je.status = 'posted';

    IF v_liability_balance < v_apply THEN
      RAISE EXCEPTION 'رصيد التزام العربون غير كافٍ لترحيله إلى عقد البيع';
    END IF;

    SELECT *
      INTO v_revenue
      FROM public.accounts
     WHERE project_id = v_unit.project_id
       AND organization_id = NEW.organization_id
       AND account_type = 'revenue'
       AND normal_balance = 'credit'
       AND currency = 'EGP'
       AND is_active
       AND account_name NOT ILIKE '%test%'
       AND account_name NOT ILIKE '%تجريب%'
     ORDER BY created_at
     LIMIT 1
     FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'أنشئ حساب إيرادات نشطًا للمشروع قبل تحويل العربون إلى دفعة بيع';
    END IF;

    PERFORM private.require_financial_record_org('accounts', v_revenue.id);

    v_description := 'ترحيل عربون حجز إلى دفعة بيع الوحدة '
      || v_unit.unit_code || ' - ' || v_res.customer_name;
    v_request := gen_random_uuid();

    INSERT INTO public.transactions
      (transaction_type, amount, transaction_date, description, project_id,
       person_id, from_account_id, to_account_id, request_id, organization_id)
    VALUES
      ('transfer', v_apply, now(), v_description, v_unit.project_id,
       NULL, v_liability.id, v_revenue.id, v_request, NEW.organization_id)
    RETURNING id INTO v_tx;

    INSERT INTO public.journal_entries
      (entry_date, description, status, transaction_id, organization_id)
    VALUES
      (now(), v_description, 'draft', v_tx, NEW.organization_id)
    RETURNING id INTO v_entry;

    INSERT INTO public.journal_lines
      (journal_entry_id, account_id, debit, credit, description, organization_id)
    VALUES
      (v_entry, v_liability.id, v_apply, 0, v_description, NEW.organization_id),
      (v_entry, v_revenue.id, 0, v_apply, v_description, NEW.organization_id);

    UPDATE public.journal_entries
       SET status = 'posted'
     WHERE id = v_entry
       AND organization_id = NEW.organization_id
       AND status = 'draft';

    IF NOT FOUND THEN
      RAISE EXCEPTION 'فشل ترحيل قيد تسوية العربون';
    END IF;

    INSERT INTO public.unit_sale_receipts
      (sale_id, account_id, amount, receipt_date, reference_number, notes,
       request_id, transaction_id, status, organization_id)
    VALUES
      (NEW.id, v_deposit.account_id, v_apply, now(),
       'RESERVATION-' || v_res.id::text, 'دفعة محولة من عربون الحجز',
       gen_random_uuid(), v_tx, 'completed', NEW.organization_id)
    RETURNING id INTO v_receipt;

    INSERT INTO public.unit_reservation_deposit_applications
      (deposit_id, sale_id, amount, receipt_id, transaction_id, organization_id)
    VALUES
      (v_deposit.id, NEW.id, v_apply, v_receipt, v_tx, NEW.organization_id);
  END LOOP;

  UPDATE public.unit_reservations
     SET status = 'converted',
         updated_at = now()
   WHERE id = v_res.id
     AND organization_id = NEW.organization_id
     AND status = 'active';

  IF FOUND THEN
    INSERT INTO public.unit_sale_reservation_links
      (sale_id, reservation_id, organization_id)
    VALUES
      (NEW.id, v_res.id, NEW.organization_id)
    ON CONFLICT (sale_id) DO NOTHING;
  END IF;

  RETURN NEW;
END;
$function$;

-- Keep trigger functions callable by PostgreSQL's trigger executor, not by API clients.
REVOKE ALL ON FUNCTION public.allocate_unit_receipt_to_installments() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.convert_active_reservations_on_unit_sale() FROM PUBLIC, anon, authenticated;

COMMIT;
