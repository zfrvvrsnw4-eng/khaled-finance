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

CREATE OR REPLACE FUNCTION public.record_project_owner_closure_payment(p_closure_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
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
 v_due numeric(18,2);
 v_description text;
BEGIN
 IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN
  RAISE EXCEPTION 'صرف مستحقات الوالد بعد إقفال المشروع متاح للمالك فقط';
 END IF;
 IF p_request_id IS NULL OR p_amount IS NULL OR p_amount<=0 THEN RAISE EXCEPTION 'مبلغ الصرف ورقم الطلب مطلوبان'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('owner-closure-payment:'||p_request_id::text,0));
 SELECT * INTO v_existing FROM public.project_closure_payments WHERE request_id=p_request_id;
 IF FOUND THEN
  IF v_existing.closure_id IS DISTINCT FROM p_closure_id OR v_existing.account_id IS DISTINCT FROM p_account_id OR v_existing.amount IS DISTINCT FROM p_amount THEN
   RAISE EXCEPTION 'رقم طلب الصرف مستخدم لعملية مختلفة';
  END IF;
  RETURN v_existing.id;
 END IF;
 SELECT * INTO v_closure FROM public.project_closures WHERE id=p_closure_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'سجل إقفال المشروع غير موجود'; END IF;
 SELECT COALESCE(SUM(amount),0) INTO v_paid FROM public.project_closure_payments WHERE closure_id=p_closure_id AND status='completed';
 v_due:=GREATEST(v_closure.owner_profit_due-v_paid,0);
 IF p_amount>v_due THEN RAISE EXCEPTION 'مبلغ الصرف يتجاوز مستحق الوالد المتبقي. المتبقي: %',v_due; END IF;
 SELECT * INTO v_cash FROM public.accounts WHERE id=p_account_id FOR UPDATE;
 IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN ('cash','bank') THEN RAISE EXCEPTION 'اختر خزينة أو حسابًا بنكيًا نشطًا'; END IF;
 IF v_cash.currency<>'EGP' OR v_cash.normal_balance<>'debit' THEN RAISE EXCEPTION 'حساب الصرف يجب أن يكون بالجنيه المصري وطبيعته مدينة'; END IF;
 IF v_cash.project_id IS DISTINCT FROM v_closure.project_id THEN RAISE EXCEPTION 'حساب الصرف مرتبط بمشروع آخر'; END IF;
 SELECT v_cash.opening_balance+COALESCE(SUM(jl.debit-jl.credit),0) INTO v_available
 FROM public.journal_lines jl JOIN public.journal_entries je ON je.id=jl.journal_entry_id
 WHERE jl.account_id=v_cash.id AND je.status='posted';
 IF v_available<p_amount THEN RAISE EXCEPTION 'رصيد الحساب غير كافٍ. المتاح: %، المطلوب: %',v_available,p_amount; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('owner-closure-profit:'||v_closure.project_id::text,0));
 SELECT id INTO v_distribution_account FROM public.accounts
 WHERE project_id=v_closure.project_id AND account_type='liability'
   AND account_category='owner_profit_payable' AND is_active ORDER BY created_at LIMIT 1 FOR UPDATE;
 IF v_distribution_account IS NULL THEN
  INSERT INTO public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category)
  SELECT 'مستحقات المالك - '||p.project_name,'liability',p.id,'EGP',0,true,'credit','owner_profit_payable'
  FROM public.projects p WHERE p.id=v_closure.project_id RETURNING id INTO v_distribution_account;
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

REVOKE ALL ON FUNCTION public.close_project_after_reconciliation(uuid,uuid,date,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.close_project_after_reconciliation(uuid,uuid,date,text) TO authenticated;
REVOKE ALL ON FUNCTION public.record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) TO authenticated;
REVOKE ALL ON TABLE public.project_closures FROM PUBLIC,anon,authenticated;
GRANT SELECT ON TABLE public.project_closures TO authenticated;
ALTER TABLE public.project_closures ENABLE ROW LEVEL SECURITY;
