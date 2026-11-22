CREATE TABLE public.project_closure_payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  closure_id uuid NOT NULL REFERENCES public.project_closures(id),
  account_id uuid NOT NULL REFERENCES public.accounts(id),
  amount numeric(18,2) NOT NULL CHECK (amount > 0),
  payment_date timestamptz NOT NULL DEFAULT now(),
  reference_number text,
  notes text,
  request_id uuid NOT NULL UNIQUE,
  transaction_id uuid NOT NULL REFERENCES public.transactions(id),
  journal_entry_id uuid NOT NULL REFERENCES public.journal_entries(id),
  status text NOT NULL DEFAULT 'completed' CHECK (status IN ('completed','reversed')),
  reversal_journal_entry_id uuid REFERENCES public.journal_entries(id),
  reversed_at timestamptz,
  reversed_by uuid REFERENCES auth.users(id),
  reversal_reason text,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.project_closure_payments ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.project_closure_payments TO authenticated;
CREATE POLICY owner_read_project_closure_payments ON public.project_closure_payments FOR SELECT TO authenticated USING (public.current_user_role()='owner');
ALTER TABLE public.transaction_audit_log DROP CONSTRAINT transaction_audit_log_action_check;
ALTER TABLE public.transaction_audit_log ADD CONSTRAINT transaction_audit_log_action_check CHECK (action IN ('edited','cancelled','settlement_payment_created','owner_closure_profit_paid'));
CREATE OR REPLACE FUNCTION public.record_project_owner_closure_payment(p_closure_id uuid,p_account_id uuid,p_amount numeric,p_payment_date timestamptz,p_reference_number text,p_notes text,p_request_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public','pg_temp' AS $function$
DECLARE v_closure public.project_closures%ROWTYPE; v_cash public.accounts%ROWTYPE; v_existing public.project_closure_payments%ROWTYPE; v_distribution_account uuid; v_transaction uuid; v_entry uuid; v_payment uuid; v_paid numeric(18,2); v_available numeric(18,2); v_due numeric(18,2); v_description text;
BEGIN
 IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN RAISE EXCEPTION 'صرف مستحقات الوالد بعد إقفال المشروع متاح للمالك فقط'; END IF;
 IF p_request_id IS NULL OR p_amount IS NULL OR p_amount<=0 THEN RAISE EXCEPTION 'مبلغ الصرف ورقم الطلب مطلوبان'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('owner-closure-payment:'||p_request_id::text,0));
 SELECT * INTO v_existing FROM public.project_closure_payments WHERE request_id=p_request_id;
 IF FOUND THEN IF v_existing.closure_id IS DISTINCT FROM p_closure_id OR v_existing.account_id IS DISTINCT FROM p_account_id OR v_existing.amount IS DISTINCT FROM p_amount THEN RAISE EXCEPTION 'رقم طلب الصرف مستخدم لعملية مختلفة'; END IF; RETURN v_existing.id; END IF;
 SELECT * INTO v_closure FROM public.project_closures WHERE id=p_closure_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'سجل إقفال المشروع غير موجود'; END IF;
 SELECT COALESCE(SUM(amount),0) INTO v_paid FROM public.project_closure_payments WHERE closure_id=p_closure_id AND status='completed';
 v_due:=GREATEST(v_closure.owner_profit_due-v_paid,0);
 IF p_amount>v_due THEN RAISE EXCEPTION 'مبلغ الصرف يتجاوز مستحق الوالد المتبقي. المتبقي: %',v_due; END IF;
 SELECT * INTO v_cash FROM public.accounts WHERE id=p_account_id FOR UPDATE;
 IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN ('cash','bank') THEN RAISE EXCEPTION 'اختر خزينة أو حسابًا بنكيًا نشطًا'; END IF;
 IF v_cash.currency<>'EGP' OR v_cash.normal_balance<>'debit' THEN RAISE EXCEPTION 'حساب الصرف يجب أن يكون بالجنيه المصري وطبيعته مدينة'; END IF;
 IF v_cash.project_id IS NOT NULL AND v_cash.project_id<>v_closure.project_id THEN RAISE EXCEPTION 'حساب الصرف مرتبط بمشروع آخر'; END IF;
 SELECT v_cash.opening_balance+COALESCE(SUM(jl.debit-jl.credit),0) INTO v_available FROM public.journal_lines jl JOIN public.journal_entries je ON je.id=jl.journal_entry_id WHERE jl.account_id=v_cash.id AND je.status='posted';
 IF v_available<p_amount THEN RAISE EXCEPTION 'رصيد الحساب غير كافٍ. المتاح: %، المطلوب: %',v_available,p_amount; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('owner-closure-profit:'||v_closure.project_id::text,0));
 SELECT id INTO v_distribution_account FROM public.accounts WHERE project_id=v_closure.project_id AND account_type='equity' AND account_category='owner_profit_distribution' AND is_active ORDER BY created_at LIMIT 1 FOR UPDATE;
 IF v_distribution_account IS NULL THEN
  INSERT INTO public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category)
  SELECT 'مستحقات أرباح المالك - '||p.project_name,'equity',p.id,'EGP',0,true,'credit','owner_profit_distribution' FROM public.projects p WHERE p.id=v_closure.project_id RETURNING id INTO v_distribution_account;
 END IF;
 v_description:='صرف مستحقات المالك بعد إقفال المشروع - '||v_closure.closing_date::text;
 INSERT INTO public.transactions(transaction_type,amount,transaction_date,description,project_id,from_account_id,to_account_id) VALUES('profit',p_amount,COALESCE(p_payment_date,now()),v_description,v_closure.project_id,v_cash.id,v_distribution_account) RETURNING id INTO v_transaction;
 INSERT INTO public.journal_entries(entry_date,description,status,transaction_id) VALUES(COALESCE(p_payment_date,now()),v_description,'draft',v_transaction) RETURNING id INTO v_entry;
 INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description) VALUES(v_entry,v_distribution_account,p_amount,0,'إقفال مستحقات أرباح المالك'),(v_entry,v_cash.id,0,p_amount,'صرف مستحقات المالك من الخزينة');
 PERFORM public.post_journal_entry(v_entry);
 INSERT INTO public.project_closure_payments(closure_id,account_id,amount,payment_date,reference_number,notes,request_id,transaction_id,journal_entry_id) VALUES(p_closure_id,p_account_id,p_amount,COALESCE(p_payment_date,now()),NULLIF(btrim(p_reference_number),''),NULLIF(btrim(p_notes),''),p_request_id,v_transaction,v_entry) RETURNING id INTO v_payment;
 INSERT INTO public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by) VALUES(v_transaction,'owner_closure_profit_paid','{}'::jsonb,jsonb_build_object('closure_payment_id',v_payment,'amount',p_amount,'account_id',p_account_id,'journal_entry_id',v_entry),'صرف مستحقات المالك بعد إقفال المشروع',auth.uid());
 RETURN v_payment;
END;
$function$;
CREATE OR REPLACE FUNCTION public.reverse_project_owner_closure_payment(p_payment_id uuid,p_reason text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public','pg_temp' AS $function$
DECLARE v_payment public.project_closure_payments%ROWTYPE; v_reversal uuid;
BEGIN
 IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN RAISE EXCEPTION 'عكس صرف مستحقات المالك متاح للمالك فقط'; END IF;
 IF p_reason IS NULL OR length(btrim(p_reason))<3 THEN RAISE EXCEPTION 'يجب إدخال سبب واضح لعكس الصرف'; END IF;
 SELECT * INTO v_payment FROM public.project_closure_payments WHERE id=p_payment_id FOR UPDATE;
 IF NOT FOUND OR v_payment.status<>'completed' THEN RAISE EXCEPTION 'عملية الصرف غير موجودة أو معكوسة مسبقًا'; END IF;
 v_reversal:=public.reverse_transaction_journal(v_payment.transaction_id,p_reason);
 UPDATE public.project_closure_payments SET status='reversed',reversal_journal_entry_id=v_reversal,reversed_at=now(),reversed_by=auth.uid(),reversal_reason=btrim(p_reason) WHERE id=p_payment_id AND status='completed';
 IF NOT FOUND THEN RAISE EXCEPTION 'تعذر تحديث حالة الصرف'; END IF;
 INSERT INTO public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by) VALUES(v_payment.transaction_id,'cancelled',jsonb_build_object('payment_id',p_payment_id,'status','completed'),jsonb_build_object('payment_id',p_payment_id,'status','reversed','reversal_journal_entry_id',v_reversal),btrim(p_reason),auth.uid());
 RETURN v_reversal;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.reverse_project_owner_closure_payment(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.reverse_project_owner_closure_payment(uuid,text) TO authenticated;
CREATE INDEX idx_project_closure_payments_closure_id ON public.project_closure_payments(closure_id);
CREATE INDEX idx_project_closure_payments_account_id ON public.project_closure_payments(account_id);
