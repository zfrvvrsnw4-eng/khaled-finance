CREATE OR REPLACE FUNCTION public.approve_project_settlement(p_settlement_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_settlement public.project_settlements%ROWTYPE;
    v_allocation public.settlement_allocations%ROWTYPE;
    v_recovery_id uuid;
    v_remaining numeric;
    v_available numeric;
    v_take numeric;
    v_loss record;
    v_total_investor_profit_due numeric(18,2);
    v_investor_payable_account uuid;
    v_investor_distribution_account uuid;
    v_accrual_entry_id uuid;
    v_accrual_description text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') <> 'owner' THEN
        RAISE EXCEPTION 'اعتماد التسويات متاح للمالك فقط';
    END IF;

    SELECT *
    INTO v_settlement
    FROM public.project_settlements
    WHERE id = p_settlement_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'التسوية غير موجودة';
    END IF;

    IF v_settlement.status <> 'draft' THEN
        RAISE EXCEPTION 'يمكن اعتماد المسودات فقط';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.settlement_allocations
        WHERE settlement_id = p_settlement_id
    ) THEN
        RAISE EXCEPTION 'يجب حساب توزيع التسوية قبل اعتمادها';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.party_loss_ledger
        WHERE settlement_id = p_settlement_id
    ) THEN
        RAISE EXCEPTION 'توجد قيود خسائر مسجلة لهذه التسوية بالفعل';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.settlement_payments sp
        JOIN public.settlement_allocations sa ON sa.id = sp.allocation_id
        WHERE sa.settlement_id = p_settlement_id
    ) THEN
        RAISE EXCEPTION 'لا يمكن اعتماد تسوية لها مدفوعات مسجلة مسبقاً';
    END IF;

    FOR v_allocation IN
        SELECT *
        FROM public.settlement_allocations
        WHERE settlement_id = p_settlement_id
        ORDER BY party_type, person_id NULLS FIRST
    LOOP
        IF v_allocation.current_loss_share > 0 THEN
            INSERT INTO public.party_loss_ledger (
                project_id, party_type, person_id, settlement_id,
                entry_type, amount, description
            )
            VALUES (
                v_settlement.project_id,
                v_allocation.party_type,
                v_allocation.person_id,
                p_settlement_id,
                'loss_created',
                v_allocation.current_loss_share,
                'خسارة معتمدة ضمن التسوية'
            );
        END IF;

        IF v_allocation.loss_recovered_from_profit > 0 THEN
            v_remaining := v_allocation.loss_recovered_from_profit;

            INSERT INTO public.party_loss_ledger (
                project_id, party_type, person_id, settlement_id,
                entry_type, amount, description
            )
            VALUES (
                v_settlement.project_id,
                v_allocation.party_type,
                v_allocation.person_id,
                p_settlement_id,
                'loss_recovered',
                v_remaining,
                'استرداد خسائر من أرباح التسوية'
            )
            RETURNING id INTO v_recovery_id;

            FOR v_loss IN
                SELECT
                    l.id,
                    l.amount,
                    COALESCE((
                        SELECT SUM(link.amount)
                        FROM public.party_loss_recovery_links link
                        WHERE link.original_loss_entry_id = l.id
                    ), 0) AS recovered
                FROM public.party_loss_ledger l
                JOIN public.project_settlements prior
                  ON prior.id = l.settlement_id
                WHERE l.project_id = v_settlement.project_id
                  AND l.party_type = v_allocation.party_type
                  AND l.person_id IS NOT DISTINCT FROM v_allocation.person_id
                  AND l.entry_type = 'loss_created'
                  AND prior.status = 'approved'
                  AND prior.period_end < v_settlement.period_start
                ORDER BY prior.period_end, l.created_at, l.id
                FOR UPDATE OF l
            LOOP
                v_available := GREATEST(v_loss.amount - v_loss.recovered, 0);

                IF v_available > 0 THEN
                    v_take := LEAST(v_remaining, v_available);

                    INSERT INTO public.party_loss_recovery_links (
                        recovery_entry_id,
                        original_loss_entry_id,
                        amount
                    )
                    VALUES (
                        v_recovery_id,
                        v_loss.id,
                        v_take
                    );

                    v_remaining := v_remaining - v_take;
                END IF;

                EXIT WHEN v_remaining <= 0;
            END LOOP;

            IF v_remaining > 0 THEN
                RAISE EXCEPTION
                    'رصيد الخسائر السابقة غير كافٍ لتسجيل الاسترداد المطلوب';
            END IF;
        END IF;
    END LOOP;

    SELECT COALESCE(SUM(net_payable),0)
    INTO v_total_investor_profit_due
    FROM public.settlement_allocations
    WHERE settlement_id=p_settlement_id
      AND party_type='investor'
      AND net_payable>0;

    IF v_total_investor_profit_due>0.01 THEN
        PERFORM pg_advisory_xact_lock(hashtextextended('investor-profit-accrual:'||v_settlement.project_id::text,0));

        SELECT id INTO v_investor_payable_account
        FROM public.accounts
        WHERE project_id=v_settlement.project_id
          AND account_type='liability'
          AND account_category='investor_profit_payable'
          AND is_active
        ORDER BY created_at
        LIMIT 1
        FOR UPDATE;

        IF v_investor_payable_account IS NULL THEN
            INSERT INTO public.accounts(
                account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category
            )
            SELECT 'أرباح مستحقة للمستثمرين - '||p.project_name,
                   'liability',p.id,'EGP',0,true,'credit','investor_profit_payable'
            FROM public.projects p
            WHERE p.id=v_settlement.project_id
            RETURNING id INTO v_investor_payable_account;
        END IF;

        SELECT id INTO v_investor_distribution_account
        FROM public.accounts
        WHERE project_id=v_settlement.project_id
          AND account_type='equity'
          AND account_category='investor_profit_distribution'
          AND is_active
        ORDER BY created_at
        LIMIT 1
        FOR UPDATE;

        IF v_investor_distribution_account IS NULL THEN
            INSERT INTO public.accounts(
                account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category
            )
            SELECT 'توزيعات أرباح المستثمرين - '||p.project_name,
                   'equity',p.id,'EGP',0,true,'credit','investor_profit_distribution'
            FROM public.projects p
            WHERE p.id=v_settlement.project_id
            RETURNING id INTO v_investor_distribution_account;
        END IF;

        v_accrual_description:='إثبات أرباح المستثمرين المستحقة - التسوية '||
            v_settlement.period_start::text||' إلى '||v_settlement.period_end::text;
        INSERT INTO public.journal_entries(entry_date,description,status,transaction_id)
        VALUES(v_settlement.period_end,v_accrual_description,'draft',NULL)
        RETURNING id INTO v_accrual_entry_id;

        INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description)
        VALUES(v_accrual_entry_id,v_investor_distribution_account,v_total_investor_profit_due,0,'توزيع أرباح المستثمرين المعتمدة'),
              (v_accrual_entry_id,v_investor_payable_account,0,v_total_investor_profit_due,'إثبات التزام أرباح مستحقة للمستثمرين');

        PERFORM public.post_journal_entry(v_accrual_entry_id);
    END IF;

    UPDATE public.project_settlements
    SET
        status = 'approved',
        approved_at = now(),
        approved_by = auth.uid()
    WHERE id = p_settlement_id
      AND status = 'draft';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'تعذر اعتماد التسوية';
    END IF;
END;
$function$
;
CREATE OR REPLACE FUNCTION public.record_investor_settlement_payment(p_allocation_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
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
    AND payment_type = 'profit_payout' AND status = 'completed';

  v_outstanding := GREATEST(v_allocation.net_payable - v_paid, 0);
  IF p_amount > v_outstanding THEN
    RAISE EXCEPTION 'مبلغ الصرف يتجاوز المتبقي للمستثمر. المتبقي: %', v_outstanding;
  END IF;

  SELECT * INTO v_cash
  FROM public.accounts
  WHERE id = p_account_id
  FOR UPDATE;
  IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN ('cash', 'bank') OR v_cash.account_name ILIKE '%test%' THEN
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
REVOKE ALL ON FUNCTION public.approve_project_settlement(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.approve_project_settlement(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.record_investor_settlement_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.record_investor_settlement_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) TO authenticated;