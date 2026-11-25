BEGIN;

-- Fix automatic closure funding: route principal returns through the selected project cash/bank account.
-- The capital withdrawal routines require project_funds as their source.
-- Fund only any shortfall from the selected cash/bank account, inside the same atomic closure transaction.
CREATE OR REPLACE FUNCTION private.close_project_with_automatic_payouts(
  p_project_id uuid,
  p_final_settlement_id uuid,
  p_closing_date date,
  p_notes text,
  p_request_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
AS $function$
DECLARE
  v_project public.projects%ROWTYPE;
  v_settlement public.project_settlements%ROWTYPE;
  v_closure public.project_closures%ROWTYPE;
  v_cash public.accounts%ROWTYPE;
  v_project_funds public.accounts%ROWTYPE;
  v_person record;
  v_allocation record;
  v_investor_account_id uuid;
  v_investor_account_count integer;
  v_project_funds_count integer;
  v_capital_balance numeric(18,2);
  v_owner_capital_balance numeric(18,2);
  v_outstanding numeric(18,2);
  v_paid numeric(18,2);
  v_owner_paid numeric(18,2);
  v_investor_profit_outstanding numeric(18,2);
  v_project_funds_available numeric(18,2);
  v_funds_top_up numeric(18,2);
  v_payment_date timestamptz;
  v_request uuid;
  v_closure_id uuid;
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'') <> 'owner' THEN
    RAISE EXCEPTION 'الإقفال النهائي متاح للمالك فقط' USING ERRCODE='42501';
  END IF;
  IF p_project_id IS NULL OR p_final_settlement_id IS NULL OR p_closing_date IS NULL OR p_request_id IS NULL THEN
    RAISE EXCEPTION 'بيانات الإقفال ورقم الطلب مطلوبة';
  END IF;

  PERFORM private.require_financial_record_org('projects',p_project_id);
  PERFORM private.require_financial_record_org('project_settlements',p_final_settlement_id);
  PERFORM pg_advisory_xact_lock(hashtextextended('project-auto-close:'||p_project_id::text,0));
  PERFORM pg_advisory_xact_lock(hashtextextended('project-auto-close-request:'||p_request_id::text,0));

  SELECT * INTO v_project
  FROM public.projects
  WHERE id=p_project_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'المشروع غير موجود'; END IF;

  SELECT * INTO v_settlement
  FROM public.project_settlements
  WHERE id=p_final_settlement_id AND project_id=p_project_id
  FOR UPDATE;
  IF NOT FOUND OR v_settlement.status<>'approved' OR v_settlement.period_end<>p_closing_date THEN
    RAISE EXCEPTION 'اختر تسوية نهائية معتمدة ينتهي تاريخها في يوم الإقفال';
  END IF;

  SELECT * INTO v_closure
  FROM public.project_closures
  WHERE project_id=p_project_id
  FOR UPDATE;
  IF FOUND THEN
    IF v_closure.final_settlement_id IS DISTINCT FROM p_final_settlement_id
       OR v_closure.closing_date IS DISTINCT FROM p_closing_date THEN
      RAISE EXCEPTION 'يوجد سجل إقفال سابق للمشروع ببيانات مختلفة؛ راجعه قبل المتابعة';
    END IF;

    SELECT COALESCE(SUM(amount),0) INTO v_paid
    FROM public.project_closure_payments
    WHERE closure_id=v_closure.id AND status='completed';
    SELECT COALESCE(SUM(amount),0) INTO v_owner_paid
    FROM public.project_owner_capital_closure_payments
    WHERE closure_id=v_closure.id AND status='completed';
    SELECT COALESCE(SUM(GREATEST(a.net_payable-COALESCE(p.paid,0),0)),0)
    INTO v_investor_profit_outstanding
    FROM public.settlement_allocations a
    JOIN public.project_settlements s ON s.id=a.settlement_id
    LEFT JOIN LATERAL (
      SELECT SUM(sp.amount) paid
      FROM public.settlement_payments sp
      WHERE sp.allocation_id=a.id AND sp.payment_type='profit_payout' AND sp.status='completed'
    ) p ON true
    WHERE s.project_id=p_project_id AND s.status='approved' AND a.party_type='investor';

    IF v_project.status='completed'
       AND v_paid+0.01>=v_closure.developer_profit_due
       AND v_owner_paid+0.01>=v_closure.owner_capital_profit_due
       AND v_investor_profit_outstanding<=0.01 THEN
      RETURN v_closure.id;
    END IF;
    RAISE EXCEPTION 'يوجد سجل إقفال سابق غير مكتمل؛ أوقفنا إعادة التنفيذ منعًا لتكرار الصرف';
  END IF;

  IF v_project.status<>'active' THEN
    RAISE EXCEPTION 'المشروع ليس نشطًا ولا يمكن بدء إقفال جديد';
  END IF;
  IF v_project.closure_cash_account_id IS NULL THEN
    RAISE EXCEPTION 'حدد حساب الخزينة/البنك الافتراضي للمشروع أولاً';
  END IF;

  SELECT * INTO v_cash
  FROM public.accounts
  WHERE id=v_project.closure_cash_account_id
    AND organization_id=v_project.organization_id
  FOR UPDATE;
  IF NOT FOUND OR NOT v_cash.is_active
     OR v_cash.account_type NOT IN ('cash','bank')
     OR v_cash.project_id IS DISTINCT FROM p_project_id
     OR v_cash.currency<>'EGP'
     OR v_cash.normal_balance<>'debit'
     OR v_cash.account_name ILIKE '%test%'
     OR v_cash.account_name ILIKE '%تجريب%' THEN
    RAISE EXCEPTION 'حساب الخزينة الافتراضي غير صالح؛ اختر حسابًا نشطًا بالجنيه ومخصصًا لهذا المشروع';
  END IF;

  SELECT COUNT(*) INTO v_project_funds_count
  FROM public.accounts
  WHERE organization_id=v_project.organization_id
    AND project_id=p_project_id AND account_type='project_funds' AND is_active;
  IF v_project_funds_count<>1 THEN
    RAISE EXCEPTION 'يجب وجود حساب أموال مشروع نشط واحد فقط قبل الإقفال';
  END IF;

  SELECT * INTO v_project_funds
  FROM public.accounts
  WHERE organization_id=v_project.organization_id
    AND project_id=p_project_id AND account_type='project_funds' AND is_active
  FOR UPDATE;

  v_payment_date := (p_closing_date::timestamp AT TIME ZONE 'Africa/Cairo');

  -- Return every investor's outstanding principal using the existing validated ledger RPC.
  FOR v_person IN
    SELECT t.person_id,
      ROUND(SUM(CASE WHEN t.transaction_type='investment' THEN t.amount
                     WHEN t.transaction_type='withdrawal' THEN -t.amount ELSE 0 END),2) AS capital_balance
    FROM public.transactions t
    WHERE t.project_id=p_project_id AND t.status='active'
      AND t.transaction_type IN ('investment','withdrawal')
    GROUP BY t.person_id
    ORDER BY t.person_id
  LOOP
    v_capital_balance := COALESCE(v_person.capital_balance,0);
    IF v_capital_balance < -0.01 THEN
      RAISE EXCEPTION 'رصيد رأس مال المستثمر % سالب؛ راجع الحركات قبل الإقفال',v_person.person_id;
    END IF;
    IF v_capital_balance > 0.01 THEN
      IF v_person.person_id IS NULL THEN
        RAISE EXCEPTION 'توجد حركة رأس مال لمستثمر دون تحديد الشخص';
      END IF;
      SELECT COUNT(*) INTO v_investor_account_count
      FROM public.accounts
      WHERE organization_id=v_project.organization_id
        AND owner_person_id=v_person.person_id
        AND account_type='investor_funds' AND is_active AND currency='EGP';
      IF v_investor_account_count<>1 THEN
        RAISE EXCEPTION 'يجب وجود حساب أموال نشط واحد بالجنيه للمستثمر %',v_person.person_id;
      END IF;
      SELECT id INTO v_investor_account_id
      FROM public.accounts
      WHERE organization_id=v_project.organization_id
        AND owner_person_id=v_person.person_id
        AND account_type='investor_funds' AND is_active AND currency='EGP'
      LIMIT 1 FOR UPDATE;

      -- Fund the project-funds ledger from the selected real cash/bank account
      -- only for the shortfall, then use the established capital-withdrawal validator.
      SELECT v_project_funds.opening_balance + COALESCE(SUM(jl.debit-jl.credit),0)
      INTO v_project_funds_available
      FROM public.journal_lines jl
      JOIN public.journal_entries je ON je.id=jl.journal_entry_id
      WHERE jl.account_id=v_project_funds.id AND je.status='posted';

      v_funds_top_up := GREATEST(ROUND(v_capital_balance-COALESCE(v_project_funds_available,0),2),0);
      IF v_funds_top_up>0.01 THEN
        PERFORM private.record_and_post_transaction(
          'transfer',v_funds_top_up,v_payment_date,
          'تجهيز أموال رد رأس مال المستثمر عند الإقفال',
          p_project_id,NULL,v_cash.id,v_project_funds.id,
          md5(p_request_id::text||':investor-capital-funding:'||v_person.person_id::text)::uuid
        );
      END IF;

      v_request := md5(p_request_id::text||':investor-capital:'||v_person.person_id::text)::uuid;
      PERFORM private.record_and_post_transaction(
        'withdrawal',v_capital_balance,v_payment_date,
        'رد كامل رأس مال المستثمر عند الإقفال',
        p_project_id,v_person.person_id,v_project_funds.id,v_investor_account_id,v_request
      );
    END IF;
  END LOOP;

  -- Return the owner's capital before the project is closed.
  SELECT COALESCE(SUM(signed_amount),0) INTO v_owner_capital_balance
  FROM public.project_owner_capital_movements
  WHERE organization_id=v_project.organization_id
    AND project_id=p_project_id AND effective_date<=p_closing_date;
  IF v_owner_capital_balance < -0.01 THEN
    RAISE EXCEPTION 'رصيد رأس مال المالك سالب؛ راجع حركات رأس المال';
  END IF;
  IF v_owner_capital_balance > 0.01 THEN
    -- Top up only the missing amount; never leave a residual project-funds balance.
    SELECT v_project_funds.opening_balance + COALESCE(SUM(jl.debit-jl.credit),0)
    INTO v_project_funds_available
    FROM public.journal_lines jl
    JOIN public.journal_entries je ON je.id=jl.journal_entry_id
    WHERE jl.account_id=v_project_funds.id AND je.status='posted';

    v_funds_top_up := GREATEST(ROUND(v_owner_capital_balance-COALESCE(v_project_funds_available,0),2),0);
    IF v_funds_top_up>0.01 THEN
      PERFORM private.record_and_post_transaction(
        'transfer',v_funds_top_up,v_payment_date,
        'تجهيز أموال رد رأس مال المالك عند الإقفال',
        p_project_id,NULL,v_cash.id,v_project_funds.id,
        md5(p_request_id::text||':owner-capital-funding')::uuid
      );
    END IF;

    v_request := md5(p_request_id::text||':owner-capital')::uuid;
    PERFORM private.post_project_owner_capital_movement(
      p_project_id,'withdrawal',v_owner_capital_balance,p_closing_date,
      'رد كامل رأس مال المالك عند الإقفال',v_request,NULL
    );
  END IF;

  -- Pay all outstanding investor profit allocations from the project's selected cash/bank account.
  FOR v_allocation IN
    SELECT a.id,a.net_payable,
      COALESCE((SELECT SUM(sp.amount) FROM public.settlement_payments sp
        WHERE sp.allocation_id=a.id AND sp.payment_type='profit_payout' AND sp.status='completed'),0) AS paid
    FROM public.settlement_allocations a
    JOIN public.project_settlements s ON s.id=a.settlement_id
    WHERE s.project_id=p_project_id AND s.status='approved' AND a.party_type='investor'
    ORDER BY s.period_end,a.person_id
  LOOP
    v_outstanding := GREATEST(ROUND(v_allocation.net_payable-v_allocation.paid,2),0);
    IF v_outstanding>0.01 THEN
      v_request := md5(p_request_id::text||':investor-profit:'||v_allocation.id::text)::uuid;
      PERFORM private.record_investor_settlement_payment(
        v_allocation.id,v_cash.id,v_outstanding,v_payment_date,
        NULL,'صرف تلقائي عند الإقفال النهائي',v_request
      );
    END IF;
  END LOOP;

  -- This existing validator creates the closure and its two owner/developer profit liabilities.
  v_closure_id := private.close_project_after_reconciliation(
    p_project_id,p_final_settlement_id,p_closing_date,p_notes
  );

  SELECT * INTO v_closure FROM public.project_closures WHERE id=v_closure_id FOR UPDATE;

  -- Pay the accumulated developer share and the owner's capital profit in the same DB transaction.
  IF v_closure.developer_profit_due>0.01 THEN
    v_request := md5(p_request_id::text||':developer-profit')::uuid;
    PERFORM private.record_project_owner_closure_payment(
      v_closure_id,v_cash.id,v_closure.developer_profit_due,v_payment_date,
      NULL,'صرف تلقائي لمستحق المطوّر عند الإقفال',v_request
    );
  END IF;

  IF v_closure.owner_capital_profit_due>0.01 THEN
    v_request := md5(p_request_id::text||':owner-capital-profit')::uuid;
    PERFORM private.record_project_owner_capital_closure_payment(
      v_closure_id,v_cash.id,v_closure.owner_capital_profit_due,v_payment_date,
      NULL,'صرف تلقائي لربح رأس مال المالك عند الإقفال',v_request
    );
  END IF;

  SELECT COALESCE(SUM(amount),0) INTO v_paid
  FROM public.project_closure_payments
  WHERE closure_id=v_closure_id AND status='completed';
  SELECT COALESCE(SUM(amount),0) INTO v_owner_paid
  FROM public.project_owner_capital_closure_payments
  WHERE closure_id=v_closure_id AND status='completed';
  SELECT COALESCE(SUM(GREATEST(a.net_payable-COALESCE(p.paid,0),0)),0)
  INTO v_investor_profit_outstanding
  FROM public.settlement_allocations a
  JOIN public.project_settlements s ON s.id=a.settlement_id
  LEFT JOIN LATERAL (
    SELECT SUM(sp.amount) paid
    FROM public.settlement_payments sp
    WHERE sp.allocation_id=a.id AND sp.payment_type='profit_payout' AND sp.status='completed'
  ) p ON true
  WHERE s.project_id=p_project_id AND s.status='approved' AND a.party_type='investor';

  IF v_paid+0.01<v_closure.developer_profit_due
     OR v_owner_paid+0.01<v_closure.owner_capital_profit_due
     OR v_investor_profit_outstanding>0.01 THEN
    RAISE EXCEPTION 'لم يكتمل التحقق من جميع المدفوعات؛ تم إلغاء عملية الإقفال بالكامل';
  END IF;

  RETURN v_closure_id;
END;
$function$;

COMMIT;
