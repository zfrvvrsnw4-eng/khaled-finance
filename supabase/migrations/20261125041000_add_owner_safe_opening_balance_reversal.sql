CREATE TABLE IF NOT EXISTS private.account_opening_balance_reversals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL,
  account_id uuid NOT NULL REFERENCES public.accounts(id) ON DELETE RESTRICT,
  original_journal_entry_id uuid NOT NULL REFERENCES public.journal_entries(id) ON DELETE RESTRICT,
  reversal_journal_entry_id uuid NOT NULL UNIQUE REFERENCES public.journal_entries(id) ON DELETE RESTRICT,
  created_by uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, original_journal_entry_id),
  UNIQUE (organization_id, account_id)
);

REVOKE ALL ON TABLE private.account_opening_balance_reversals FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.reverse_erroneous_account_opening_balance(p_account_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
AS $function$
DECLARE
  v_org_id uuid;
  v_account public.accounts%ROWTYPE;
  v_entry_id uuid;
  v_reversal_id uuid;
  v_existing uuid;
  v_entry_count integer;
  v_line_count integer;
  v_debit numeric(18,2);
  v_credit numeric(18,2);
  v_account_debit numeric(18,2);
  v_account_credit numeric(18,2);
  v_tx_count integer;
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() <> 'owner' THEN
    RAISE EXCEPTION 'تصحيح الرصيد الافتتاحي متاح لمالك المؤسسة فقط';
  END IF;

  PERFORM private.require_financial_record_org('accounts', p_account_id);
  v_org_id := private.current_organization_id();

  SELECT * INTO v_account
  FROM public.accounts
  WHERE id = p_account_id AND organization_id = v_org_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'الحساب غير موجود داخل المؤسسة الحالية'; END IF;

  SELECT reversal_journal_entry_id INTO v_existing
  FROM private.account_opening_balance_reversals
  WHERE organization_id = v_org_id AND account_id = p_account_id;
  IF v_existing IS NOT NULL THEN RETURN v_existing; END IF;

  IF v_account.account_type NOT IN ('cash','bank')
     OR v_account.normal_balance <> 'debit'
     OR COALESCE(v_account.opening_balance,0) <> 0 THEN
    RAISE EXCEPTION 'الحساب لا يطابق شروط تصحيح رصيد افتتاحي نقدي/بنكي';
  END IF;

  SELECT COUNT(DISTINCT je.id), (array_agg(DISTINCT je.id))[1]
  INTO v_entry_count, v_entry_id
  FROM public.journal_entries je
  JOIN public.journal_lines jl ON jl.journal_entry_id = je.id
  WHERE je.organization_id = v_org_id AND jl.account_id = p_account_id;

  IF v_entry_count <> 1 OR v_entry_id IS NULL THEN
    RAISE EXCEPTION 'الحساب مرتبط بأكثر من قيد؛ تم إيقاف التصحيح لحماية السجل المالي';
  END IF;

  PERFORM 1 FROM public.journal_entries
  WHERE id = v_entry_id AND organization_id = v_org_id
    AND status = 'posted' AND transaction_id IS NULL
    AND description = 'قيد افتتاحي للحساب: ' || v_account.account_name
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'القيد الوحيد ليس قيدًا افتتاحيًا مطابقًا للحساب'; END IF;

  SELECT COUNT(*), COALESCE(SUM(debit),0), COALESCE(SUM(credit),0),
         COALESCE(SUM(debit) FILTER (WHERE account_id=p_account_id),0),
         COALESCE(SUM(credit) FILTER (WHERE account_id=p_account_id),0)
  INTO v_line_count,v_debit,v_credit,v_account_debit,v_account_credit
  FROM public.journal_lines WHERE journal_entry_id = v_entry_id;

  IF v_line_count <> 2 OR v_debit <> 3000000 OR v_credit <> 3000000
     OR v_account_debit <> 3000000 OR v_account_credit <> 0 THEN
    RAISE EXCEPTION 'القيد الافتتاحي لا يطابق مبلغ 3,000,000 جنيه؛ لم يتم تعديله';
  END IF;

  SELECT COUNT(*) INTO v_tx_count
  FROM public.transactions
  WHERE from_account_id = p_account_id OR to_account_id = p_account_id;
  IF v_tx_count <> 0 THEN
    RAISE EXCEPTION 'توجد معاملات مالية مرتبطة بالحساب؛ لا يمكن عكسه كرصيد افتتاحي فقط';
  END IF;

  INSERT INTO public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  VALUES (now(),'عكس القيد الافتتاحي رقم ' ||
          (SELECT entry_number::text FROM public.journal_entries WHERE id=v_entry_id) ||
          ' - ' || v_account.account_name,'draft',NULL,v_org_id)
  RETURNING id INTO v_reversal_id;

  INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  SELECT v_reversal_id,account_id,credit,debit,
         'عكس القيد الافتتاحي للحساب: ' || v_account.account_name,v_org_id
  FROM public.journal_lines
  WHERE journal_entry_id = v_entry_id;

  UPDATE public.journal_entries
  SET status = 'posted'
  WHERE id = v_reversal_id AND organization_id = v_org_id AND status = 'draft';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر ترحيل القيد العكسي'; END IF;

  INSERT INTO private.account_opening_balance_reversals(
    organization_id,account_id,original_journal_entry_id,reversal_journal_entry_id,created_by
  ) VALUES (v_org_id,p_account_id,v_entry_id,v_reversal_id,auth.uid());

  UPDATE public.accounts SET is_active = false
  WHERE id = p_account_id AND organization_id = v_org_id;

  RETURN v_reversal_id;
END;
$function$;

REVOKE ALL ON FUNCTION private.reverse_erroneous_account_opening_balance(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.reverse_erroneous_account_opening_balance(uuid) TO authenticated;
GRANT USAGE ON SCHEMA private TO authenticated;

CREATE OR REPLACE FUNCTION public.reverse_erroneous_account_opening_balance(p_account_id uuid)
RETURNS uuid
LANGUAGE sql
SECURITY INVOKER
SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
AS $function$
  SELECT private.reverse_erroneous_account_opening_balance(p_account_id);
$function$;

REVOKE ALL ON FUNCTION public.reverse_erroneous_account_opening_balance(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reverse_erroneous_account_opening_balance(uuid) TO authenticated;
