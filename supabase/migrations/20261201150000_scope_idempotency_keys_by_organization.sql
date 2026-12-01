BEGIN;

-- Scope idempotency keys to the active organization.
-- Existing global request_id uniqueness is replaced with tenant-scoped uniqueness.
-- Preflight is safe because existing global unique indexes/constraint already prevent duplicate request IDs.

BEGIN;

DROP INDEX IF EXISTS public.transactions_request_id_unique;
CREATE UNIQUE INDEX transactions_org_request_id_uidx
  ON public.transactions (organization_id, request_id)
  WHERE request_id IS NOT NULL;

DROP INDEX IF EXISTS public.settlement_payments_request_id_uidx;
CREATE UNIQUE INDEX settlement_payments_org_request_id_uidx
  ON public.settlement_payments (organization_id, request_id)
  WHERE request_id IS NOT NULL;

ALTER TABLE public.project_closure_payments
  DROP CONSTRAINT IF EXISTS project_closure_payments_request_id_key;
CREATE UNIQUE INDEX project_closure_payments_org_request_id_uidx
  ON public.project_closure_payments (organization_id, request_id)
  WHERE request_id IS NOT NULL;

CREATE OR REPLACE FUNCTION private.record_and_post_transaction(p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_existing public.transactions%ROWTYPE;
    v_transaction_id uuid;
BEGIN
    IF p_project_id IS NOT NULL THEN PERFORM private.require_financial_record_org('projects', p_project_id); END IF;
    IF p_person_id IS NOT NULL THEN PERFORM private.require_financial_record_org('people', p_person_id); END IF;
    PERFORM private.require_financial_record_org('accounts', p_from_account_id);
    PERFORM private.require_financial_record_org('accounts', p_to_account_id);
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مصرح لك بتسجيل الحركات المالية';
    END IF;

    IF p_request_id IS NULL THEN
        RAISE EXCEPTION 'رقم الطلب مطلوب لمنع تكرار الحركة';
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended(private.require_current_organization()::text || ':' || p_request_id::text, 0)
    );

    SELECT * INTO v_existing
    FROM public.transactions
    WHERE organization_id = private.require_current_organization() AND request_id = p_request_id;

    IF FOUND THEN
        IF v_existing.transaction_type IS DISTINCT FROM p_transaction_type
           OR v_existing.amount IS DISTINCT FROM p_amount
           OR v_existing.description IS DISTINCT FROM p_description
           OR v_existing.project_id IS DISTINCT FROM p_project_id
           OR v_existing.person_id IS DISTINCT FROM p_person_id
           OR v_existing.from_account_id IS DISTINCT FROM p_from_account_id
           OR v_existing.to_account_id IS DISTINCT FROM p_to_account_id
           OR (
               p_transaction_date IS NOT NULL
               AND v_existing.transaction_date IS DISTINCT FROM p_transaction_date
           )
        THEN
            RAISE EXCEPTION 'رقم الطلب مستخدم لحركة مختلفة';
        END IF;

        RETURN v_existing.id;
    END IF;

    v_transaction_id := public.record_and_post_transaction(
        p_transaction_type,
        p_amount,
        p_transaction_date,
        p_description,
        p_project_id,
        p_person_id,
        p_from_account_id,
        p_to_account_id
    );

    UPDATE public.transactions
    SET request_id = p_request_id
    WHERE id = v_transaction_id;

    RETURN v_transaction_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION private.edit_transaction(p_transaction_id uuid, p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_reason text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_original public.transactions%ROWTYPE;
    v_replacement public.transactions%ROWTYPE;
    v_replacement_id uuid;
    v_reversal_entry_id uuid;
    v_existing_id uuid;
    v_audit_id uuid;
BEGIN
    PERFORM private.require_financial_record_org('transactions', p_transaction_id);
    IF p_project_id IS NOT NULL THEN PERFORM private.require_financial_record_org('projects', p_project_id); END IF;
    IF p_person_id IS NOT NULL THEN PERFORM private.require_financial_record_org('people', p_person_id); END IF;
    PERFORM private.require_financial_record_org('accounts', p_from_account_id);
    PERFORM private.require_financial_record_org('accounts', p_to_account_id);
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(private.current_organization_membership_role(), '')
       NOT IN ('organization_owner', 'accountant') THEN
        RAISE EXCEPTION 'غير مصرح لك بتعديل الحركات';
    END IF;

    IF p_transaction_id IS NULL THEN
        RAISE EXCEPTION 'رقم الحركة الأصلية مطلوب';
    END IF;

    IF p_request_id IS NULL THEN
        RAISE EXCEPTION 'رقم طلب التعديل مطلوب';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) < 3 THEN
        RAISE EXCEPTION 'يجب إدخال سبب واضح للتعديل';
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended(private.require_current_organization()::text || ':' || p_request_id::text, 0)
    );

    SELECT id
    INTO v_existing_id
    FROM public.transactions
    WHERE organization_id = private.require_current_organization() AND request_id = p_request_id;

    IF FOUND THEN
        SELECT id
        INTO v_audit_id
        FROM public.transaction_audit_log
        WHERE transaction_id = p_transaction_id
          AND action = 'edited'
          AND new_data->>'request_id' = p_request_id::text
          AND new_data->>'replacement_transaction_id'
              = v_existing_id::text;

        IF FOUND THEN
            RETURN v_existing_id;
        END IF;

        RAISE EXCEPTION 'رقم الطلب مستخدم في عملية أخرى';
    END IF;

    SELECT *
    INTO v_original
    FROM public.transactions
    WHERE id = p_transaction_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'الحركة الأصلية غير موجودة';
    END IF;

    IF v_original.status <> 'active' THEN
        RAISE EXCEPTION 'لا يمكن تعديل حركة غير نشطة أو سبق تعديلها';
    END IF;

    IF EXISTS (SELECT 1 FROM public.settlement_payments sp WHERE sp.transaction_id = p_transaction_id) OR EXISTS (SELECT 1 FROM public.project_closure_payments cp WHERE cp.transaction_id = p_transaction_id) THEN
        RAISE EXCEPTION 'لا يمكن تعديل حركة صرف مرتبطة بتسوية؛ استخدم إجراء عكس الصرف المخصص';
    END IF;

    v_reversal_entry_id :=
        public.reverse_transaction_journal(
            p_transaction_id,
            trim(p_reason)
        );

    UPDATE public.transactions
    SET status = 'superseded'
    WHERE id = p_transaction_id AND status = 'active';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'تعذر تحديث حالة الحركة الأصلية';
    END IF;

    v_replacement_id :=
        public.record_and_post_transaction(
            p_transaction_type,
            p_amount,
            p_transaction_date,
            p_description,
            p_project_id,
            p_person_id,
            p_from_account_id,
            p_to_account_id,
            p_request_id
        );

    UPDATE public.transactions SET replaced_by_transaction_id = v_replacement_id WHERE id = p_transaction_id AND status = 'superseded';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'تعذر تحديث حالة الحركة الأصلية';
    END IF;

    SELECT *
    INTO v_replacement
    FROM public.transactions
    WHERE id = v_replacement_id;

    INSERT INTO public.transaction_audit_log (
        transaction_id,
        action,
        old_data,
        new_data,
        reason,
        performed_by
    )
    VALUES (
        p_transaction_id,
        'edited',
        to_jsonb(v_original),
        jsonb_build_object(
            'status', 'superseded',
            'reversal_journal_entry_id', v_reversal_entry_id,
            'replacement_transaction_id', v_replacement_id,
            'request_id', p_request_id,
            'replacement_transaction', to_jsonb(v_replacement)
        ),
        trim(p_reason),
        auth.uid()
    );

    RETURN v_replacement_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION private.record_investor_settlement_payment(p_allocation_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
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
  v_payable_account_id uuid;
  v_payable_available numeric(18,2);
  v_transaction_id uuid;
  v_entry_id uuid;
  v_payment_id uuid;
  v_paid numeric(18,2);
  v_outstanding numeric(18,2);
  v_available numeric(18,2);
  v_description text;
BEGIN
    PERFORM private.require_financial_record_org('settlement_allocations', p_allocation_id);
    PERFORM private.require_financial_record_org('accounts', p_account_id);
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
  PERFORM pg_advisory_xact_lock(hashtextextended(private.require_current_organization()::text || ':settlement-payment:' || p_request_id::text, 0));

  SELECT * INTO v_existing
  FROM public.settlement_payments
  WHERE organization_id = private.require_current_organization() AND request_id = p_request_id;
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
    AND payment_type = 'profit_payout' AND status = 'completed';

  v_outstanding := GREATEST(v_allocation.net_payable - v_paid, 0);
  IF p_amount > v_outstanding THEN
    RAISE EXCEPTION 'مبلغ الصرف يتجاوز المتبقي للمستثمر. المتبقي: %', v_outstanding;
  END IF;

  SELECT * INTO v_cash
  FROM public.accounts
  WHERE id = p_account_id
  FOR UPDATE;
  IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN ('cash', 'bank') OR (v_cash.account_name ILIKE '%test%' OR v_cash.account_name ILIKE '%تجريب%') THEN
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

  PERFORM pg_advisory_xact_lock(hashtextextended('investor-profit-accrual:' || v_settlement.project_id::text, 0));
  SELECT id INTO v_payable_account_id
  FROM public.accounts
  WHERE account_type='liability'
    AND project_id=v_settlement.project_id
    AND account_category='investor_profit_payable'
    AND currency='EGP' AND normal_balance='credit'
    AND is_active=true
  ORDER BY created_at
  LIMIT 1
  FOR UPDATE;

  IF v_payable_account_id IS NULL THEN
    RAISE EXCEPTION 'لا يوجد حساب التزام معتمد لأرباح المستثمرين؛ تأكد من اعتماد التسوية محاسبيًا';
  END IF;

  SELECT a.opening_balance+COALESCE(SUM(jl.credit-jl.debit),0)
  INTO v_payable_available
  FROM public.accounts a
  LEFT JOIN public.journal_lines jl ON jl.account_id=a.id
  LEFT JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
  WHERE a.id=v_payable_account_id
  GROUP BY a.id,a.opening_balance;

  IF v_payable_available IS NULL OR v_payable_available<p_amount THEN
    RAISE EXCEPTION 'رصيد التزام أرباح المستثمرين غير كافٍ. المتاح: %، المطلوب: %',COALESCE(v_payable_available,0),p_amount;
  END IF;

  v_description := 'صرف أرباح مستحقة للمستثمر - التسوية ' || v_settlement.period_start::text || ' إلى ' || v_settlement.period_end::text;
  INSERT INTO public.transactions (
    transaction_type, amount, transaction_date, description, project_id, person_id, from_account_id, to_account_id
  )
  VALUES (
    'profit', p_amount, COALESCE(p_payment_date, now()), v_description,
    v_settlement.project_id, v_allocation.person_id, v_cash.id, v_payable_account_id
  )
  RETURNING id INTO v_transaction_id;

  INSERT INTO public.journal_entries (entry_date, description, status, transaction_id)
  VALUES (COALESCE(p_payment_date, now()), v_description, 'draft', v_transaction_id)
  RETURNING id INTO v_entry_id;

  INSERT INTO public.journal_lines (journal_entry_id, account_id, debit, credit, description)
  VALUES
    (v_entry_id, v_payable_account_id, p_amount, 0, 'تخفيض التزام أرباح مستحقة للمستثمر'),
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

  INSERT INTO public.transaction_audit_log (
    transaction_id, action, old_data, new_data, reason, performed_by
  ) VALUES (
    v_transaction_id, 'settlement_payment_created', '{}'::jsonb,
    jsonb_build_object('payment_id', v_payment_id, 'amount', p_amount, 'account_id', p_account_id, 'journal_entry_id', v_entry_id),
    'صرف أرباح مستحقة للمستثمر من تسوية معتمدة', auth.uid()
  );

  RETURN v_payment_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION private.record_project_owner_closure_payment(p_closure_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
 v_closure public.project_closures%ROWTYPE;
 v_cash public.accounts%ROWTYPE;
 v_existing public.project_closure_payments%ROWTYPE;
 v_distribution_account uuid;
 v_transaction uuid;
 v_entry uuid;
 v_payment uuid;
 v_paid numeric(18,2);
 v_available numeric(18,2);
 v_payable_available numeric(18,2);
 v_due numeric(18,2);
 v_description text;
BEGIN
    PERFORM private.require_financial_record_org('project_closures', p_closure_id);
    PERFORM private.require_financial_record_org('accounts', p_account_id);
 IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN
  RAISE EXCEPTION 'صرف مستحقات المطوّر بعد إقفال المشروع متاح للمالك فقط';
 END IF;
 IF p_request_id IS NULL OR p_amount IS NULL OR p_amount<=0 THEN RAISE EXCEPTION 'مبلغ الصرف ورقم الطلب مطلوبان'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(private.require_current_organization()::text || ':owner-closure-payment:'||p_request_id::text,0));
 SELECT * INTO v_existing FROM public.project_closure_payments WHERE organization_id=private.require_current_organization() AND request_id=p_request_id;
 IF FOUND THEN
  IF v_existing.closure_id IS DISTINCT FROM p_closure_id OR v_existing.account_id IS DISTINCT FROM p_account_id OR v_existing.amount IS DISTINCT FROM p_amount THEN
   RAISE EXCEPTION 'رقم طلب الصرف مستخدم لعملية مختلفة';
  END IF;
  RETURN v_existing.id;
 END IF;
 SELECT * INTO v_closure FROM public.project_closures WHERE id=p_closure_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'سجل إقفال المشروع غير موجود'; END IF;
 SELECT COALESCE(SUM(amount),0) INTO v_paid FROM public.project_closure_payments WHERE closure_id=p_closure_id AND status='completed';
 v_due:=GREATEST(v_closure.developer_profit_due-v_paid,0);
 IF p_amount>v_due THEN RAISE EXCEPTION 'مبلغ الصرف يتجاوز مستحق المطوّر المتبقي. المتبقي: %',v_due; END IF;
 SELECT * INTO v_cash FROM public.accounts WHERE id=p_account_id FOR UPDATE;
 IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN ('cash','bank') OR (v_cash.account_name ILIKE '%test%' OR v_cash.account_name ILIKE '%تجريب%') THEN RAISE EXCEPTION 'اختر خزينة أو حسابًا بنكيًا نشطًا'; END IF;
 IF v_cash.currency<>'EGP' OR v_cash.normal_balance<>'debit' THEN RAISE EXCEPTION 'حساب الصرف يجب أن يكون بالجنيه المصري وطبيعته مدينة'; END IF;
 IF v_cash.project_id IS DISTINCT FROM v_closure.project_id THEN RAISE EXCEPTION 'حساب الصرف مرتبط بمشروع آخر'; END IF;
 SELECT v_cash.opening_balance+COALESCE(SUM(jl.debit-jl.credit),0) INTO v_available
 FROM public.journal_lines jl JOIN public.journal_entries je ON je.id=jl.journal_entry_id
 WHERE jl.account_id=v_cash.id AND je.status='posted';
 IF v_available<p_amount THEN RAISE EXCEPTION 'رصيد الحساب غير كافٍ. المتاح: %، المطلوب: %',v_available,p_amount; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('owner-closure-profit:'||v_closure.project_id::text,0));
 SELECT id INTO v_distribution_account FROM public.accounts
 WHERE project_id=v_closure.project_id AND account_type='liability'
   AND account_category='owner_profit_payable' AND currency='EGP' AND normal_balance='credit' AND is_active ORDER BY created_at LIMIT 1 FOR UPDATE;
 IF v_distribution_account IS NULL THEN
  RAISE EXCEPTION 'لا يوجد حساب التزام معتمد لمستحقات المالك؛ أعد مراجعة إقفال المشروع';
 END IF;
 SELECT a.opening_balance+COALESCE(SUM(jl.credit-jl.debit),0) INTO v_payable_available
 FROM public.accounts a
 LEFT JOIN public.journal_lines jl ON jl.account_id=a.id
 LEFT JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
 WHERE a.id=v_distribution_account
 GROUP BY a.id,a.opening_balance;
 IF v_payable_available IS NULL OR v_payable_available<p_amount THEN
  RAISE EXCEPTION 'رصيد التزام مستحقات المالك غير كافٍ. المتاح: %، المطلوب: %',COALESCE(v_payable_available,0),p_amount;
 END IF;
 v_description:='صرف مستحقات المالك بعد إقفال المشروع - '||v_closure.closing_date::text;
 INSERT INTO public.transactions(transaction_type,amount,transaction_date,description,project_id,from_account_id,to_account_id)
 VALUES('profit',p_amount,COALESCE(p_payment_date,now()),v_description,v_closure.project_id,v_cash.id,v_distribution_account)
 RETURNING id INTO v_transaction;
 INSERT INTO public.journal_entries(entry_date,description,status,transaction_id)
 VALUES(COALESCE(p_payment_date,now()),v_description,'draft',v_transaction) RETURNING id INTO v_entry;
 INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description)
 VALUES(v_entry,v_distribution_account,p_amount,0,'تخفيض التزام مستحقات المالك'),
       (v_entry,v_cash.id,0,p_amount,'صرف مستحقات المالك من الخزينة');
 PERFORM public.post_journal_entry(v_entry);
 INSERT INTO public.project_closure_payments(closure_id,account_id,amount,payment_date,reference_number,notes,request_id,transaction_id,journal_entry_id)
 VALUES(p_closure_id,p_account_id,p_amount,COALESCE(p_payment_date,now()),NULLIF(btrim(p_reference_number),''),NULLIF(btrim(p_notes),''),p_request_id,v_transaction,v_entry)
 RETURNING id INTO v_payment;
 INSERT INTO public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by)
 VALUES(v_transaction,'owner_closure_profit_paid','{}'::jsonb,
  jsonb_build_object('closure_payment_id',v_payment,'amount',p_amount,'account_id',p_account_id,'journal_entry_id',v_entry),
  'صرف مستحقات المالك بعد إقفال المشروع',auth.uid());
 RETURN v_payment;
END;
$function$
;

COMMIT;

COMMIT;
