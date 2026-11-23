-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_and_post_transaction(p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_transaction_id uuid;
    v_entry_id uuid;
    v_from public.accounts%ROWTYPE;
    v_to public.accounts%ROWTYPE;
    v_project_status text;
    v_available_balance numeric;
    v_person_available_capital numeric;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مصرح لك بتسجيل الحركات المالية';
    END IF;

    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'المبلغ يجب أن يكون أكبر من صفر';
    END IF;

    IF p_transaction_type NOT IN (
        'income', 'expense', 'transfer', 'investment', 'withdrawal'
    ) THEN
        RAISE EXCEPTION 'نوع الحركة غير مدعوم';
    END IF;
    IF p_project_id IS NOT NULL THEN
        SELECT status INTO v_project_status FROM public.projects WHERE id = p_project_id;
        IF NOT FOUND OR v_project_status <> 'active' THEN
            RAISE EXCEPTION 'لا يمكن تسجيل حركة جديدة على مشروع غير نشط أو مكتمل';
        END IF;
    END IF;

    IF p_from_account_id IS NULL OR p_to_account_id IS NULL
       OR p_from_account_id = p_to_account_id THEN
        RAISE EXCEPTION 'يجب اختيار حسابين مختلفين';
    END IF;

    PERFORM a.id
    FROM public.accounts a
    WHERE a.id IN (p_from_account_id, p_to_account_id)
    ORDER BY a.id
    FOR UPDATE;

    SELECT * INTO v_from
    FROM public.accounts
    WHERE id = p_from_account_id AND is_active = true;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'حساب المصدر غير موجود أو غير نشط';
    END IF;

    SELECT * INTO v_to
    FROM public.accounts
    WHERE id = p_to_account_id AND is_active = true;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'حساب الوجهة غير موجود أو غير نشط';
    END IF;

    IF v_from.currency IS DISTINCT FROM v_to.currency THEN
        RAISE EXCEPTION 'لا يمكن تسجيل حركة بين حسابين بعملتين مختلفتين';
    END IF;
    IF v_from.currency <> 'EGP' OR v_to.currency <> 'EGP' THEN
        RAISE EXCEPTION 'النظام يدعم حاليًا تسجيل الحركات بالجنيه المصري فقط حتى إضافة معالجة فروق العملة';
    END IF;

    IF p_transaction_type IN ('investment', 'withdrawal') THEN
        IF p_project_id IS NULL OR p_person_id IS NULL THEN
            RAISE EXCEPTION 'الاستثمار والسحب يحتاجان مشروعًا ومستثمرًا';
        END IF;

        SELECT status INTO v_project_status
        FROM public.projects
        WHERE id = p_project_id;

        IF NOT FOUND OR v_project_status <> 'active' THEN
            RAISE EXCEPTION 'المشروع غير موجود أو غير نشط';
        END IF;

        IF p_transaction_type = 'investment' THEN
            IF v_from.account_type <> 'investor_funds'
               OR v_from.owner_person_id IS DISTINCT FROM p_person_id
               OR v_to.account_type <> 'project_funds'
               OR v_to.project_id IS DISTINCT FROM p_project_id
            THEN
                RAISE EXCEPTION 'حسابات الاستثمار غير صحيحة';
            END IF;
        ELSE
            IF v_from.account_type <> 'project_funds'
               OR v_from.project_id IS DISTINCT FROM p_project_id
               OR v_to.account_type <> 'investor_funds'
               OR v_to.owner_person_id IS DISTINCT FROM p_person_id
            THEN
                RAISE EXCEPTION 'حسابات السحب غير صحيحة';
            END IF;

            SELECT
                v_from.opening_balance +
                COALESCE(SUM(jl.debit - jl.credit), 0)
            INTO v_available_balance
            FROM public.journal_lines jl
            JOIN public.journal_entries je
                ON je.id = jl.journal_entry_id
            WHERE jl.account_id = v_from.id
              AND je.status = 'posted';

            PERFORM pg_advisory_xact_lock(hashtextextended('investor-capital:' || p_project_id::text || ':' || p_person_id::text, 0));
            SELECT COALESCE(SUM(CASE WHEN t.transaction_type = 'investment' THEN t.amount WHEN t.transaction_type = 'withdrawal' THEN -t.amount ELSE 0 END), 0)
            INTO v_person_available_capital
            FROM public.transactions t
            WHERE t.project_id = p_project_id
              AND t.person_id = p_person_id
              AND t.status = 'active'
              AND t.transaction_type IN ('investment', 'withdrawal');
            IF v_person_available_capital < p_amount THEN
                RAISE EXCEPTION 'رصيد رأس مال المستثمر غير كافٍ. المتاح: %، المطلوب: %', v_person_available_capital, p_amount;
            END IF;
            IF v_available_balance < p_amount THEN
                RAISE EXCEPTION
                    'رصيد المشروع غير كافٍ. المتاح: %، المطلوب: %',
                    v_available_balance, p_amount;
            END IF;
        END IF;

    ELSIF p_transaction_type = 'income' THEN
        IF p_project_id IS NULL
           OR v_from.account_type <> 'revenue'
           OR v_from.project_id IS DISTINCT FROM p_project_id
           OR v_to.account_type NOT IN ('cash', 'bank')
           OR (v_to.project_id IS NOT NULL AND v_to.project_id <> p_project_id)
        THEN
            RAISE EXCEPTION 'حسابات الدخل غير صحيحة';
        END IF;

    ELSIF p_transaction_type = 'expense' THEN
        IF p_project_id IS NULL
           OR v_from.account_type NOT IN ('cash', 'bank')
           OR (v_from.project_id IS NOT NULL AND v_from.project_id <> p_project_id)
           OR v_to.account_type <> 'expense'
           OR v_to.project_id IS DISTINCT FROM p_project_id
        THEN
            RAISE EXCEPTION 'حسابات المصروف غير صحيحة';
        END IF;
        IF v_from.currency <> v_to.currency OR v_from.normal_balance <> 'debit' THEN
            RAISE EXCEPTION 'عملة أو طبيعة حساب الدفع غير صحيحة';
        END IF;
        SELECT v_from.opening_balance + COALESCE(SUM(jl.debit - jl.credit), 0)
        INTO v_available_balance FROM public.journal_lines jl
        JOIN public.journal_entries je ON je.id = jl.journal_entry_id
        WHERE jl.account_id = v_from.id AND je.status = 'posted';
        IF v_available_balance < p_amount THEN
            RAISE EXCEPTION 'رصيد حساب الدفع غير كافٍ. المتاح: %، المطلوب: %', v_available_balance, p_amount;
        END IF;

    ELSIF p_transaction_type = 'transfer' THEN
        IF v_from.account_type NOT IN ('cash', 'bank', 'project_funds')
           OR v_to.account_type NOT IN ('cash', 'bank', 'project_funds')
           OR (v_from.account_type = 'project_funds' AND v_to.account_type = 'project_funds')
        THEN
            RAISE EXCEPTION 'التحويل متاح بين الخزينة والبنك وأموال المشروع';
        END IF;
        IF (v_from.account_type = 'project_funds' AND v_from.project_id IS NULL)
           OR (v_to.account_type = 'project_funds' AND v_to.project_id IS NULL) THEN
            RAISE EXCEPTION 'حساب أموال المشروع يجب أن يكون مرتبطًا بمشروع';
        END IF;
        IF v_from.project_id IS NOT NULL AND v_to.project_id IS NOT NULL AND v_from.project_id <> v_to.project_id THEN
            RAISE EXCEPTION 'لا يمكن التحويل مباشرة بين حسابات مشروعين مختلفين';
        END IF;
        IF p_project_id IS DISTINCT FROM COALESCE(v_from.project_id, v_to.project_id) THEN
            RAISE EXCEPTION 'المشروع المحدد لا يطابق نطاق حسابات التحويل';
        END IF;
        IF v_from.normal_balance <> 'debit' OR v_to.normal_balance <> 'debit' THEN
            RAISE EXCEPTION 'طبيعة حسابات التحويل غير صحيحة';
        END IF;
        SELECT v_from.opening_balance + COALESCE(SUM(jl.debit - jl.credit), 0)
        INTO v_available_balance FROM public.journal_lines jl
        JOIN public.journal_entries je ON je.id = jl.journal_entry_id
        WHERE jl.account_id = v_from.id AND je.status = 'posted';
        IF v_available_balance < p_amount THEN
            RAISE EXCEPTION 'رصيد حساب المصدر غير كافٍ للتحويل. المتاح: %، المطلوب: %', v_available_balance, p_amount;
        END IF;
    END IF;

    INSERT INTO public.transactions (
        transaction_type, amount, transaction_date,
        description, project_id, person_id,
        from_account_id, to_account_id
    )
    VALUES (
        p_transaction_type, p_amount,
        COALESCE(p_transaction_date, now()),
        p_description, p_project_id, p_person_id,
        p_from_account_id, p_to_account_id
    )
    RETURNING id INTO v_transaction_id;

    INSERT INTO public.journal_entries (
        entry_date, description, status, transaction_id
    )
    VALUES (
        COALESCE(p_transaction_date, now()),
        p_description, 'draft', v_transaction_id
    )
    RETURNING id INTO v_entry_id;

    INSERT INTO public.journal_lines (
        journal_entry_id, account_id, debit, credit, description
    )
    VALUES
        (v_entry_id, v_to.id, p_amount, 0, p_description),
        (v_entry_id, v_from.id, 0, p_amount, p_description);

    UPDATE public.journal_entries
    SET status = 'posted'
    WHERE id = v_entry_id AND status = 'draft';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'فشل ترحيل قيد اليومية';
    END IF;

    RETURN v_transaction_id;
END;
$function$
;
