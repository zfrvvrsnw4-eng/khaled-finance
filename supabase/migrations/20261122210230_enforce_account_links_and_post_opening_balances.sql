ALTER TABLE public.accounts
  ADD CONSTRAINT accounts_investor_funds_owner_required
  CHECK (account_type <> 'investor_funds' OR owner_person_id IS NOT NULL);

ALTER TABLE public.accounts
  ADD CONSTRAINT accounts_project_funds_project_required
  CHECK (account_type <> 'project_funds' OR project_id IS NOT NULL);

ALTER TABLE public.accounts
  ADD CONSTRAINT accounts_opening_balance_must_be_zero
  CHECK (opening_balance = 0);

DROP TRIGGER IF EXISTS set_account_normal_balance ON public.accounts;
CREATE TRIGGER set_account_normal_balance
BEFORE INSERT OR UPDATE OF account_type, normal_balance
ON public.accounts
FOR EACH ROW
EXECUTE FUNCTION public.set_account_normal_balance();

CREATE OR REPLACE FUNCTION public.create_account_with_opening_balance(
    p_account_name text,
    p_account_type text,
    p_project_id uuid,
    p_owner_person_id uuid,
    p_currency text,
    p_opening_amount numeric,
    p_account_category text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_role text;
    v_account_id uuid;
    v_equity_account_id uuid;
    v_entry_id uuid;
    v_normal_balance text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    v_role := COALESCE(public.current_user_role(), '');
    IF v_role NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مسموح بإنشاء الحسابات';
    END IF;

    IF NULLIF(btrim(p_account_name), '') IS NULL THEN
        RAISE EXCEPTION 'اسم الحساب مطلوب';
    END IF;

    IF p_opening_amount IS NULL OR p_opening_amount < 0 THEN
        RAISE EXCEPTION 'الرصيد الافتتاحي يجب ألا يكون سالبًا';
    END IF;

    IF p_account_type = 'investor_funds' AND p_owner_person_id IS NULL THEN
        RAISE EXCEPTION 'يجب ربط حساب أموال المستثمر بشخص';
    END IF;

    IF p_account_type IN ('project_funds', 'revenue', 'expense') AND p_project_id IS NULL THEN
        RAISE EXCEPTION 'يجب ربط حساب أموال المشروع أو الإيرادات أو المصروفات بمشروع';
    END IF;

    IF p_opening_amount > 0
       AND p_account_type NOT IN ('cash', 'bank', 'asset', 'liability', 'personal') THEN
        RAISE EXCEPTION 'الرصيد الافتتاحي مسموح فقط لحسابات النقدية والبنوك والأصول والالتزامات والحسابات الشخصية';
    END IF;

    IF p_opening_amount > 0 AND v_role <> 'owner' THEN
        RAISE EXCEPTION 'إدخال رصيد افتتاحي يحتاج اعتماد المالك';
    END IF;

    INSERT INTO public.accounts (
        account_name, account_type, project_id, owner_person_id,
        currency, opening_balance, is_active, account_category
    )
    VALUES (
        btrim(p_account_name), p_account_type, p_project_id, p_owner_person_id,
        COALESCE(NULLIF(p_currency, ''), 'EGP'), 0, true, NULLIF(btrim(p_account_category), '')
    )
    RETURNING id INTO v_account_id;

    IF p_opening_amount > 0 THEN
        SELECT normal_balance
        INTO v_normal_balance
        FROM public.accounts
        WHERE id = v_account_id;

        PERFORM pg_advisory_xact_lock(hashtextextended('khaled-finance-opening-equity', 0));

        SELECT id
        INTO v_equity_account_id
        FROM public.accounts
        WHERE account_name = 'حقوق الملكية - الأرصدة الافتتاحية'
          AND account_type = 'equity'
          AND project_id IS NULL
          AND owner_person_id IS NULL
          AND is_active = true
        ORDER BY created_at
        LIMIT 1
        FOR UPDATE;

        IF v_equity_account_id IS NULL THEN
            INSERT INTO public.accounts (
                account_name, account_type, currency, opening_balance,
                is_active, account_category
            )
            VALUES (
                'حقوق الملكية - الأرصدة الافتتاحية', 'equity',
                COALESCE(NULLIF(p_currency, ''), 'EGP'), 0,
                true, 'opening_balance_equity'
            )
            RETURNING id INTO v_equity_account_id;
        END IF;

        INSERT INTO public.journal_entries(entry_date, description, status)
        VALUES (now(), 'قيد افتتاحي للحساب: ' || btrim(p_account_name), 'draft')
        RETURNING id INTO v_entry_id;

        IF v_normal_balance = 'debit' THEN
            INSERT INTO public.journal_lines(journal_entry_id, account_id, debit, credit, description)
            VALUES
              (v_entry_id, v_account_id, p_opening_amount, 0, 'الرصيد الافتتاحي للحساب'),
              (v_entry_id, v_equity_account_id, 0, p_opening_amount, 'مقابل الرصيد الافتتاحي');
        ELSE
            INSERT INTO public.journal_lines(journal_entry_id, account_id, debit, credit, description)
            VALUES
              (v_entry_id, v_equity_account_id, p_opening_amount, 0, 'مقابل الرصيد الافتتاحي'),
              (v_entry_id, v_account_id, 0, p_opening_amount, 'الرصيد الافتتاحي للحساب');
        END IF;

        PERFORM public.post_journal_entry(v_entry_id);
    END IF;

    RETURN v_account_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_account_with_opening_balance(text,text,uuid,uuid,text,numeric,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_account_with_opening_balance(text,text,uuid,uuid,text,numeric,text) TO authenticated;
