CREATE OR REPLACE FUNCTION public.prepare_project_settlement_v2(p_settlement_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_settlement record;
    v_project record;
    v_agreement record;

    v_revenue numeric := 0;
    v_expenses numeric := 0;
    v_net_result numeric := 0;

    v_agreement_count integer := 0;
    v_total_capital numeric := 0;
    v_profit_pct_sum numeric := 0;
    v_loss_pct_sum numeric := 0;

    v_profit_pct numeric;
    v_loss_pct numeric;

    v_opening_loss numeric;
    v_profit_base numeric;
    v_recovered numeric;
    v_baba_cut numeric;
    v_current_loss numeric;
    v_closing_loss numeric;
    v_net_profit numeric;

    v_baba_gross_profit numeric := 0;
    v_baba_opening_loss numeric := 0;
    v_baba_recovered numeric := 0;
    v_baba_current_loss numeric := 0;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مسموح بتجهيز التسوية';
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
        RAISE EXCEPTION 'يمكن تجهيز المسودات فقط';
    END IF;

    IF NOT public.can_prepare_settlement(p_settlement_id) THEN
        RAISE EXCEPTION
        'لا يمكن إعادة تجهيز هذه التسوية لوجود حركات خسائر أو مدفوعات مرتبطة بها';
    END IF;

    SELECT *
    INTO v_project
    FROM public.projects
    WHERE id = v_settlement.project_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'المشروع غير موجود';
    END IF;

    IF v_settlement.period_start IS NULL
       OR v_settlement.period_end IS NULL
       OR v_settlement.period_end < v_settlement.period_start
    THEN
        RAISE EXCEPTION 'فترة التسوية غير صحيحة';
    END IF;
    IF EXISTS (
        SELECT 1 FROM public.project_settlements s
        WHERE s.project_id = v_settlement.project_id
          AND s.id <> p_settlement_id
          AND s.status IN ('draft','approved')
          AND s.period_start <= v_settlement.period_end
          AND s.period_end >= v_settlement.period_start
    ) THEN
        RAISE EXCEPTION 'فترة التسوية تتداخل مع تسوية أخرى مسودة أو معتمدة';
    END IF;


    SELECT
        COUNT(*),
        COALESCE(SUM(a.capital_amount), 0),
        COALESCE(SUM(a.investor_profit_allocation_pct), 0),
        COALESCE(SUM(a.investor_loss_allocation_pct), 0)
    INTO
        v_agreement_count,
        v_total_capital,
        v_profit_pct_sum,
        v_loss_pct_sum
    FROM public.agreements a
    WHERE a.project_id = v_settlement.project_id
      AND a.valid_from <= v_settlement.period_start
      AND (a.valid_to IS NULL OR a.valid_to >= v_settlement.period_end)
          AND (NOT a.is_terminated OR a.valid_to IS NOT NULL);

    IF v_agreement_count = 0 THEN
        RAISE EXCEPTION 'لا توجد اتفاقات سارية طوال فترة التسوية';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.agreements a
        WHERE a.project_id = v_settlement.project_id
          AND a.valid_from <= v_settlement.period_start
          AND (a.valid_to IS NULL OR a.valid_to >= v_settlement.period_end)
          AND (NOT a.is_terminated OR a.valid_to IS NOT NULL)
        GROUP BY a.person_id
        HAVING COUNT(*) > 1
    ) THEN
        RAISE EXCEPTION 'يوجد أكثر من اتفاق سارٍ لنفس المستثمر';
    END IF;

    IF v_project.profit_distribution_method = 'capital' THEN
        IF v_total_capital <= 0 THEN
            RAISE EXCEPTION 'إجمالي رأس المال يجب أن يكون أكبر من صفر';
        END IF;
    ELSIF v_profit_pct_sum <> 100 THEN
        RAISE EXCEPTION 'مجموع نسب توزيع الأرباح يجب أن يساوي 100%%';
    END IF;

    IF v_project.loss_distribution_method = 'capital' THEN
        IF v_total_capital <= 0 THEN
            RAISE EXCEPTION 'إجمالي رأس المال يجب أن يكون أكبر من صفر';
        END IF;
    ELSIF v_loss_pct_sum <> 100 THEN
        RAISE EXCEPTION 'مجموع نسب توزيع خسائر المستثمرين يجب أن يساوي 100%%';
    END IF;

    SELECT total_revenue, total_expenses, net_result
    INTO v_revenue, v_expenses, v_net_result
    FROM public.get_project_financial_result(
        v_settlement.project_id,
        v_settlement.period_start,
        v_settlement.period_end
    );

    UPDATE public.project_settlements
    SET
        total_project_profit = GREATEST(v_net_result, 0),
        total_project_loss = GREATEST(-v_net_result, 0)
    WHERE id = p_settlement_id;

    DELETE FROM public.settlement_allocations
    WHERE settlement_id = p_settlement_id;

    DELETE FROM public.settlement_agreement_snapshots
    WHERE settlement_id = p_settlement_id;

    FOR v_agreement IN
        SELECT a.*
        FROM public.agreements a
        WHERE a.project_id = v_settlement.project_id
          AND a.valid_from <= v_settlement.period_start
          AND (a.valid_to IS NULL OR a.valid_to >= v_settlement.period_end)
          AND (NOT a.is_terminated OR a.valid_to IS NOT NULL)
        ORDER BY a.person_id
    LOOP
        IF v_project.profit_distribution_method = 'capital' THEN
            v_profit_pct :=
                v_agreement.capital_amount / v_total_capital * 100;
        ELSE
            v_profit_pct := v_agreement.investor_profit_allocation_pct;
        END IF;

        IF v_project.loss_distribution_method = 'capital' THEN
            v_loss_pct :=
                v_agreement.capital_amount / v_total_capital * 100;
        ELSE
            v_loss_pct := v_agreement.investor_loss_allocation_pct;
        END IF;

        INSERT INTO public.settlement_agreement_snapshots (
            settlement_id,
            person_id,
            original_agreement_id,
            capital_amount,
            investor_profit_allocation_pct,
            investor_loss_allocation_pct,
            baba_profit_cut_pct
        )
        VALUES (
            p_settlement_id,
            v_agreement.person_id,
            v_agreement.id,
            v_agreement.capital_amount,
            v_profit_pct,
            v_loss_pct,
            v_agreement.baba_profit_cut_pct
        );

        v_opening_loss := public.get_party_opening_loss(
            v_settlement.project_id,
            'investor',
            v_agreement.person_id,
            v_settlement.period_start
        );

        v_profit_base :=
            GREATEST(v_net_result, 0) * v_profit_pct / 100;

        v_recovered := LEAST(v_profit_base, v_opening_loss);

        v_baba_cut :=
            (v_profit_base - v_recovered)
            * v_agreement.baba_profit_cut_pct / 100;

        v_net_profit :=
            v_profit_base - v_recovered - v_baba_cut;

        v_current_loss :=
            GREATEST(-v_net_result, 0)
            * (100 - v_project.baba_loss_share_pct)
            / 100
            * v_loss_pct / 100;

        v_closing_loss :=
            v_opening_loss - v_recovered + v_current_loss;

        INSERT INTO public.settlement_allocations (
            settlement_id,
            party_type,
            person_id,
            profit_base_share,
            baba_profit_cut,
            net_profit_entitlement,
            opening_loss_balance,
            current_loss_share,
            loss_recovered_from_profit,
            closing_loss_balance,
            net_payable
        )
        VALUES (
            p_settlement_id,
            'investor',
            v_agreement.person_id,
            v_profit_base,
            v_baba_cut,
            v_net_profit,
            v_opening_loss,
            v_current_loss,
            v_recovered,
            v_closing_loss,
            v_net_profit
        );

        v_baba_gross_profit :=
            v_baba_gross_profit + v_baba_cut;
    END LOOP;

    v_baba_opening_loss := public.get_party_opening_loss(
        v_settlement.project_id,
        'owner',
        NULL,
        v_settlement.period_start
    );

    v_baba_recovered :=
        LEAST(v_baba_gross_profit, v_baba_opening_loss);

    v_baba_current_loss :=
        GREATEST(-v_net_result, 0)
        * v_project.baba_loss_share_pct / 100;

    IF v_baba_gross_profit > 0
       OR v_baba_opening_loss > 0
       OR v_baba_current_loss > 0
    THEN
        INSERT INTO public.settlement_allocations (
            settlement_id,
            party_type,
            person_id,
            profit_base_share,
            baba_profit_cut,
            net_profit_entitlement,
            opening_loss_balance,
            current_loss_share,
            loss_recovered_from_profit,
            closing_loss_balance,
            net_payable
        )
        VALUES (
            p_settlement_id,
            'owner',
            NULL,
            v_baba_gross_profit,
            0,
            v_baba_gross_profit - v_baba_recovered,
            v_baba_opening_loss,
            v_baba_current_loss,
            v_baba_recovered,
            v_baba_opening_loss
                - v_baba_recovered
                + v_baba_current_loss,
            v_baba_gross_profit - v_baba_recovered
        );
    END IF;

END;
$function$
;
CREATE OR REPLACE FUNCTION public.close_project_after_reconciliation(p_project_id uuid, p_final_settlement_id uuid, p_closing_date date, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_project public.projects%ROWTYPE;
  v_settlement public.project_settlements%ROWTYPE;
  v_closure_id uuid;
  v_capital_outstanding numeric(18,2);
  v_investor_profit_outstanding numeric(18,2);
  v_unrecovered_losses numeric(18,2);
  v_owner_profit_due numeric(18,2);
  v_capital_returned numeric(18,2);
  v_project_cash_available numeric(18,2);
  v_owner_payable_account uuid;
  v_owner_distribution_account uuid;
  v_owner_accrual_entry uuid;
  v_owner_accrual_description text;
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN
    RAISE EXCEPTION 'إقفال المشروع متاح للمالك فقط';
  END IF;
  IF p_project_id IS NULL OR p_final_settlement_id IS NULL OR p_closing_date IS NULL THEN
    RAISE EXCEPTION 'بيانات الإقفال غير مكتملة';
  END IF;

  SELECT * INTO v_project FROM public.projects WHERE id=p_project_id FOR UPDATE;
  IF NOT FOUND OR v_project.status<>'active' THEN
    RAISE EXCEPTION 'المشروع غير موجود أو ليس نشطًا';
  END IF;
  IF EXISTS(SELECT 1 FROM public.project_closures WHERE project_id=p_project_id) THEN
    RAISE EXCEPTION 'تم إقفال المشروع مسبقًا';
  END IF;

  SELECT * INTO v_settlement FROM public.project_settlements
  WHERE id=p_final_settlement_id AND project_id=p_project_id FOR UPDATE;
  IF NOT FOUND OR v_settlement.status<>'approved' OR v_settlement.period_end<>p_closing_date THEN
    RAISE EXCEPTION 'يجب اختيار تسوية نهائية معتمدة تنتهي في تاريخ الإقفال';
  END IF;
  IF EXISTS(SELECT 1 FROM public.project_settlements WHERE project_id=p_project_id AND status='draft') THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود تسويات مسودة غير معتمدة';
  END IF;
  IF EXISTS(SELECT 1 FROM public.project_settlements WHERE project_id=p_project_id AND status='approved' AND period_end>p_closing_date) THEN
    RAISE EXCEPTION 'توجد تسوية معتمدة بعد تاريخ الإقفال';
  END IF;
  IF EXISTS(
    SELECT 1 FROM public.project_settlements a
    JOIN public.project_settlements b ON b.project_id=a.project_id AND b.id>a.id
    WHERE a.project_id=p_project_id
      AND a.status='approved' AND b.status='approved'
      AND a.period_start<=b.period_end AND b.period_start<=a.period_end
  ) THEN
    RAISE EXCEPTION 'لا يمكن إقفال المشروع لوجود فترات تسوية معتمدة متداخلة';
  END IF;


  IF EXISTS(
    SELECT 1 FROM public.agreements a
    WHERE a.project_id=p_project_id
      AND ((NOT a.is_terminated AND a.valid_to IS NULL) OR a.valid_to>p_closing_date)
  ) THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود اتفاقيات مستثمرين سارية بعد تاريخ الإقفال';
  END IF;

  IF EXISTS(
    SELECT 1 FROM public.transactions t
    WHERE t.project_id=p_project_id AND t.status='active'
      AND t.transaction_date::date>p_closing_date
  ) THEN
    RAISE EXCEPTION 'توجد حركات مالية بتاريخ بعد تاريخ الإقفال';
  END IF;

  IF EXISTS(
    SELECT 1 FROM public.transactions t
    WHERE t.project_id=p_project_id AND t.status='active'
      AND t.transaction_type IN ('income','expense')
      AND t.transaction_date::date<=p_closing_date
      AND NOT EXISTS(
        SELECT 1 FROM public.project_settlements s
        WHERE s.project_id=p_project_id AND s.status='approved'
          AND t.transaction_date::date BETWEEN s.period_start AND s.period_end
      )
  ) THEN
    RAISE EXCEPTION 'توجد إيرادات أو مصروفات لم تدخل في أي تسوية معتمدة';
  END IF;

  SELECT COALESCE(SUM(ABS(person_capital)),0) INTO v_capital_outstanding
  FROM(
    SELECT person_id,
      SUM(CASE WHEN transaction_type='investment' THEN amount WHEN transaction_type='withdrawal' THEN -amount ELSE 0 END) person_capital
    FROM public.transactions
    WHERE project_id=p_project_id AND status='active'
      AND transaction_type IN ('investment','withdrawal')
    GROUP BY person_id
  ) balances
  WHERE ABS(person_capital)>0.01;
  IF v_capital_outstanding>0.01 THEN
    RAISE EXCEPTION 'لا يمكن الإقفال قبل تسوية رأس مال كل مستثمر. إجمالي الرصيد غير المسوى: %',v_capital_outstanding;
  END IF;

  SELECT COALESCE(SUM(GREATEST(
    a.net_payable-COALESCE((
      SELECT SUM(sp.amount) FROM public.settlement_payments sp
      WHERE sp.allocation_id=a.id AND sp.payment_type='profit_payout' AND sp.status='completed'
    ),0),0)),0)
  INTO v_investor_profit_outstanding
  FROM public.settlement_allocations a
  JOIN public.project_settlements s ON s.id=a.settlement_id
  WHERE s.project_id=p_project_id AND s.status='approved' AND a.party_type='investor';
  IF v_investor_profit_outstanding>0.01 THEN
    RAISE EXCEPTION 'لا يمكن الإقفال قبل صرف مستحقات المستثمرين. المتبقي: %',v_investor_profit_outstanding;
  END IF;

  SELECT COALESCE(SUM(GREATEST(losses.total-COALESCE(recoveries.total,0),0)),0)
  INTO v_unrecovered_losses
  FROM(
    SELECT l.party_type,l.person_id,SUM(l.amount) total
    FROM public.party_loss_ledger l
    JOIN public.project_settlements s ON s.id=l.settlement_id
    WHERE l.project_id=p_project_id AND l.entry_type='loss_created' AND s.status='approved'
    GROUP BY l.party_type,l.person_id
  ) losses
  LEFT JOIN(
    SELECT original.party_type,original.person_id,SUM(link.amount) total
    FROM public.party_loss_recovery_links link
    JOIN public.party_loss_ledger original ON original.id=link.original_loss_entry_id
    JOIN public.party_loss_ledger recovery ON recovery.id=link.recovery_entry_id
    JOIN public.project_settlements rs ON rs.id=recovery.settlement_id
    JOIN public.project_settlements os ON os.id=original.settlement_id
    WHERE original.project_id=p_project_id AND original.entry_type='loss_created'
      AND recovery.entry_type='loss_recovered' AND rs.status='approved' AND os.status='approved'
    GROUP BY original.party_type,original.person_id
  ) recoveries USING(party_type,person_id);
  IF v_unrecovered_losses>0.01 THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود خسائر غير مستردة على الأطراف. المتبقي: %',v_unrecovered_losses;
  END IF;

  IF EXISTS(
    SELECT a.id FROM public.accounts a
    LEFT JOIN public.journal_lines jl ON jl.account_id=a.id
    LEFT JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
    WHERE a.project_id=p_project_id AND a.account_type='project_funds'
    GROUP BY a.id,a.opening_balance
    HAVING a.normal_balance<>'debit'
      OR ABS(a.opening_balance+COALESCE(SUM(jl.debit-jl.credit) FILTER(WHERE je.status='posted'),0))>0.01
  ) THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود رصيد متبقٍ أو طبيعة غير صحيحة في حساب أموال المشروع';
  END IF;

  SELECT COALESCE(SUM(a.opening_balance+COALESCE(movement.balance,0)),0)
  INTO v_project_cash_available
  FROM public.accounts a
  LEFT JOIN LATERAL(
    SELECT SUM(jl.debit-jl.credit) balance
    FROM public.journal_lines jl
    JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
    WHERE jl.account_id=a.id
  ) movement ON true
  WHERE a.project_id=p_project_id AND a.account_type IN ('cash','bank') AND a.is_active=true;

  IF EXISTS(
    SELECT a.id FROM public.accounts a
    LEFT JOIN public.journal_lines jl ON jl.account_id=a.id
    LEFT JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
    WHERE a.project_id=p_project_id AND a.account_type IN ('cash','bank')
    GROUP BY a.id,a.opening_balance,a.is_active
    HAVING (a.is_active AND a.normal_balance<>'debit')
      OR (a.is_active AND a.opening_balance+COALESCE(SUM(jl.debit-jl.credit) FILTER(WHERE je.status='posted'),0)<-0.01)
      OR (NOT a.is_active AND ABS(a.opening_balance+COALESCE(SUM(jl.debit-jl.credit) FILTER(WHERE je.status='posted'),0))>0.01)
  ) THEN
    RAISE EXCEPTION 'يوجد حساب خزينة أو بنك غير نشط أو برصيد سالب/طبيعة غير صحيحة';
  END IF;

  SELECT COALESCE(SUM(a.net_payable),0) INTO v_owner_profit_due
  FROM public.settlement_allocations a
  JOIN public.project_settlements s ON s.id=a.settlement_id
  WHERE s.project_id=p_project_id AND s.status='approved' AND a.party_type='owner';

  IF ABS(v_project_cash_available-v_owner_profit_due)>0.01 THEN
    RAISE EXCEPTION 'يجب تسوية رصيد خزينة المشروع مع مستحق المالك قبل الإقفال. المتاح: %، المستحق: %',v_project_cash_available,v_owner_profit_due;
  END IF;

  SELECT COALESCE(SUM(amount),0) INTO v_capital_returned
  FROM public.transactions
  WHERE project_id=p_project_id AND status='active' AND transaction_type='withdrawal';

  INSERT INTO public.project_closures(
    project_id,final_settlement_id,closing_date,capital_returned,owner_profit_due,notes,closed_by
  ) VALUES(
    p_project_id,p_final_settlement_id,p_closing_date,v_capital_returned,v_owner_profit_due,NULLIF(btrim(p_notes),''),auth.uid()
  ) RETURNING id INTO v_closure_id;

  IF v_owner_profit_due > 0.01 THEN
    SELECT id INTO v_owner_payable_account FROM public.accounts
    WHERE project_id=p_project_id AND account_type='liability'
      AND account_category='owner_profit_payable' AND is_active
    ORDER BY created_at LIMIT 1 FOR UPDATE;
    IF v_owner_payable_account IS NULL THEN
      INSERT INTO public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category)
      SELECT 'مستحقات المالك - '||p.project_name,'liability',p.id,'EGP',0,true,'credit','owner_profit_payable'
      FROM public.projects p WHERE p.id=p_project_id
      RETURNING id INTO v_owner_payable_account;
    END IF;
    SELECT id INTO v_owner_distribution_account FROM public.accounts
    WHERE project_id=p_project_id AND account_type='equity'
      AND account_category='owner_profit_distribution' AND is_active
    ORDER BY created_at LIMIT 1 FOR UPDATE;
    IF v_owner_distribution_account IS NULL THEN
      INSERT INTO public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category)
      SELECT 'توزيعات أرباح المالك - '||p.project_name,'equity',p.id,'EGP',0,true,'credit','owner_profit_distribution'
      FROM public.projects p WHERE p.id=p_project_id
      RETURNING id INTO v_owner_distribution_account;
    END IF;
    v_owner_accrual_description:='إثبات مستحقات أرباح المالك عند إقفال المشروع - '||p_closing_date::text;
    INSERT INTO public.journal_entries(entry_date,description,status,transaction_id)
    VALUES(p_closing_date,v_owner_accrual_description,'draft',NULL)
    RETURNING id INTO v_owner_accrual_entry;
    INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description)
    VALUES(v_owner_accrual_entry,v_owner_distribution_account,v_owner_profit_due,0,'توزيع أرباح المالك عند إقفال المشروع'),
          (v_owner_accrual_entry,v_owner_payable_account,0,v_owner_profit_due,'إثبات التزام مستحق للمالك');
    PERFORM public.post_journal_entry(v_owner_accrual_entry);
  END IF;

  UPDATE public.projects SET status='completed' WHERE id=p_project_id AND status='active';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر تغيير حالة المشروع إلى مكتمل'; END IF;
  RETURN v_closure_id;
END;
$function$
;
REVOKE ALL ON FUNCTION public.prepare_project_settlement_v2(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.prepare_project_settlement_v2(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.close_project_after_reconciliation(uuid,uuid,date,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.close_project_after_reconciliation(uuid,uuid,date,text) TO authenticated;