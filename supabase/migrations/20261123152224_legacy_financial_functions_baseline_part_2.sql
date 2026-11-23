set search_path = public, auth, extensions, pg_temp;

-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.prevent_overlapping_project_settlements()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.period_start IS NULL OR NEW.period_end IS NULL OR NEW.period_end < NEW.period_start THEN
        RAISE EXCEPTION 'فترة التسوية غير صحيحة';
    END IF;

    IF NEW.status <> 'reversed' THEN
        PERFORM pg_advisory_xact_lock(hashtextextended(NEW.project_id::text, 0));

        IF EXISTS (
            SELECT 1
            FROM public.project_settlements existing
            WHERE existing.project_id = NEW.project_id
              AND existing.id IS DISTINCT FROM NEW.id
              AND existing.status <> 'reversed'
              AND daterange(existing.period_start, existing.period_end, '[]')
                  && daterange(NEW.period_start, NEW.period_end, '[]')
        ) THEN
            RAISE EXCEPTION 'توجد تسوية أخرى تتداخل مع هذه الفترة للمشروع';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.prevent_unsettled_unit_reservation_transition()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare v_deposited numeric(18,2); v_refunded numeric(18,2); v_applied numeric(18,2);
begin
 if old.status='active' and new.status='cancelled' then
   select coalesce((select sum(d.amount) from public.unit_reservation_deposits d where d.reservation_id=old.id),0),
          coalesce((select sum(r.amount) from public.unit_reservation_deposit_refunds r join public.unit_reservation_deposits d on d.id=r.deposit_id where d.reservation_id=old.id),0)
   into v_deposited,v_refunded;
   if v_refunded < v_deposited then raise exception 'لا يمكن إلغاء الحجز قبل رد كامل العربون المحصل. المحصل: %، المردود: %',v_deposited,v_refunded; end if;
 end if;
 if old.status='active' and new.status='converted' then
   select coalesce((select sum(d.amount) from public.unit_reservation_deposits d where d.reservation_id=old.id),0),
          coalesce((select sum(r.amount) from public.unit_reservation_deposit_refunds r join public.unit_reservation_deposits d on d.id=r.deposit_id where d.reservation_id=old.id),0),
          coalesce((select sum(a.amount) from public.unit_reservation_deposit_applications a join public.unit_reservation_deposits d on d.id=a.deposit_id where d.reservation_id=old.id),0)
   into v_deposited,v_refunded,v_applied;
   if v_applied <> v_deposited-v_refunded then
     raise exception 'لا يمكن تحويل الحجز إلى بيع قبل ترحيل صافي العربون بالكامل على عقد البيع. الصافي: %، المرحل: %',v_deposited-v_refunded,v_applied;
   end if;
 end if;
 return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_account_identity_after_posting()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF (
        NEW.account_type IS DISTINCT FROM OLD.account_type
        OR NEW.project_id IS DISTINCT FROM OLD.project_id
        OR NEW.owner_person_id IS DISTINCT FROM OLD.owner_person_id
        OR NEW.currency IS DISTINCT FROM OLD.currency
    ) AND EXISTS (
        SELECT 1
        FROM public.journal_lines jl
        WHERE jl.account_id = OLD.id
    ) THEN
        RAISE EXCEPTION 'لا يمكن تغيير نوع الحساب أو ربطه بعد استخدامه في قيود يومية؛ أنشئ حسابًا جديدًا بدلًا من ذلك';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_approved_loss_recovery_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    related_ids uuid[];
    linked_settlement_id uuid;
    settlement_status text;
BEGIN
    IF TG_OP = 'INSERT' THEN
        related_ids := ARRAY[NEW.recovery_entry_id];
    ELSIF TG_OP = 'UPDATE' THEN
        related_ids := ARRAY[
            OLD.recovery_entry_id,
            NEW.recovery_entry_id
        ];
    ELSE
        related_ids := ARRAY[OLD.recovery_entry_id];
    END IF;

    FOR linked_settlement_id IN
        SELECT DISTINCT settlement_id
        FROM public.party_loss_ledger
        WHERE id = ANY(related_ids)
    LOOP
        SELECT status
        INTO settlement_status
        FROM public.project_settlements
        WHERE id = linked_settlement_id;

        IF settlement_status IN ('approved', 'reversed') THEN
            RAISE EXCEPTION
                'Cannot change recovery links of a finalized settlement';
        END IF;
    END LOOP;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_linked_loss_ledger()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.party_loss_recovery_links
        WHERE recovery_entry_id = OLD.id
           OR original_loss_entry_id = OLD.id
    ) THEN
        RAISE EXCEPTION
            'Cannot modify or delete a loss entry linked to a recovery';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_posted_journal_entry()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF OLD.status = 'posted' THEN
        RAISE EXCEPTION 'Posted journal entries cannot be changed or deleted';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    IF NEW.status NOT IN ('draft', 'posted') THEN
        RAISE EXCEPTION 'Invalid journal entry status transition';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_posted_journal_lines()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_entry_id uuid;
    v_status text;
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_entry_id := OLD.journal_entry_id;
    ELSE
        v_entry_id := NEW.journal_entry_id;
    END IF;

    SELECT status INTO v_status
    FROM public.journal_entries
    WHERE id = v_entry_id;

    IF v_status = 'posted' THEN
        RAISE EXCEPTION 'Lines of posted entries cannot be changed';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_user_profile_role()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.role IS DISTINCT FROM OLD.role
       AND public.current_user_role() IS DISTINCT FROM 'owner'
    THEN
        RAISE EXCEPTION 'Only owner can change user roles';
    END IF;

    RETURN NEW;
END;
$function$
;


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


-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_and_post_transaction(p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_existing public.transactions%ROWTYPE;
    v_transaction_id uuid;
BEGIN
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
        hashtextextended(p_request_id::text, 0)
    );

    SELECT * INTO v_existing
    FROM public.transactions
    WHERE request_id = p_request_id;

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


-- Production-derived function definitions. Schema only; no row data.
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


-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_project_cost(p_project_id uuid, p_cost_type text, p_amount numeric, p_cost_date timestamp with time zone, p_description text, p_account_id uuid, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_account public.accounts%rowtype;
 v_expense_account_id uuid;
 v_existing public.project_cost_entries%rowtype;
 v_transaction_id uuid;
 v_cost_id uuid;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل تكاليف المشروعات'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ التكلفة ورقم الطلب مطلوبان'; end if;
 if p_cost_type not in ('land','construction','engineering','permits','utilities','marketing','other') then raise exception 'نوع التكلفة غير صحيح'; end if;
 if nullif(btrim(p_description),'') is null then raise exception 'وصف التكلفة مطلوب'; end if;
 perform pg_advisory_xact_lock(hashtextextended('project-cost:'||p_request_id::text,0));
 select * into v_existing from public.project_cost_entries where request_id=p_request_id;
 if found then
  if v_existing.project_id is distinct from p_project_id or v_existing.cost_type is distinct from p_cost_type or v_existing.amount is distinct from p_amount or v_existing.account_id is distinct from p_account_id then raise exception 'رقم الطلب مستخدم لتكلفة مختلفة'; end if;
  return v_existing.id;
 end if;
 select * into v_account from public.accounts where id=p_account_id for update;
 if not found or not v_account.is_active or v_account.account_type not in ('cash','bank') or v_account.currency<>'EGP' then raise exception 'اختر خزينة أو حسابًا بنكيًا نشطًا بالجنيه المصري'; end if;
 if v_account.project_id is not null and v_account.project_id<>p_project_id then raise exception 'حساب الصرف مرتبط بمشروع آخر'; end if;
 select id into v_expense_account_id from public.accounts
 where project_id=p_project_id and account_type='expense' and currency='EGP' and is_active
 and account_name not ilike '%test%' and account_name not ilike '%تجريب%'
 order by created_at limit 1 for update;
 if v_expense_account_id is null then raise exception 'لا يوجد حساب مصروفات نشط لهذا المشروع. أضف حساب مصروفات من قسم الحسابات أولًا'; end if;
 v_transaction_id:=public.record_and_post_transaction('expense',p_amount,coalesce(p_cost_date,now()),p_description,p_project_id,null,p_account_id,v_expense_account_id,p_request_id);
 insert into public.project_cost_entries(project_id,cost_type,amount,cost_date,description,account_id,transaction_id,request_id)
 values(p_project_id,p_cost_type,p_amount,coalesce(p_cost_date,now()),p_description,p_account_id,v_transaction_id,p_request_id)
 returning id into v_cost_id;
 return v_cost_id;
end;
$function$
;


-- Production-derived function definitions. Schema only; no row data.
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
 v_payable_available numeric(18,2);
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


-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_unit_reservation_deposit(p_reservation_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_res public.unit_reservations%rowtype; v_unit public.project_units%rowtype; v_cash public.accounts%rowtype;
 v_liability public.accounts%rowtype; v_existing public.unit_reservation_deposits%rowtype;
 v_tx_id uuid; v_entry_id uuid; v_deposit_id uuid; v_collected numeric(18,2); v_description text;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل عربون الحجز'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ العربون ورقم الطلب مطلوبان ويجب أن يكون المبلغ أكبر من صفر'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-reservation-deposit:'||p_request_id::text,0));
 select * into v_existing from public.unit_reservation_deposits where request_id=p_request_id;
 if found then
  if v_existing.reservation_id is distinct from p_reservation_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لعربون مختلف'; end if;
  return v_existing.id;
 end if;
 if exists(select 1 from public.transactions where request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if;
 select * into v_res from public.unit_reservations where id=p_reservation_id for update;
 if not found or v_res.status<>'active' then raise exception 'الحجز غير موجود أو لم يعد نشطًا'; end if;
 select * into v_unit from public.project_units where id=v_res.unit_id;
 if not found then raise exception 'الوحدة المرتبطة بالحجز غير موجودة'; end if;
 select coalesce(sum(d.amount),0) into v_collected from public.unit_reservation_deposits d where d.reservation_id=p_reservation_id;
 if p_amount>greatest(v_res.deposit_agreed-v_collected,0) then raise exception 'مبلغ العربون يتجاوز المتبقي المتفق عليه: %',greatest(v_res.deposit_agreed-v_collected,0); end if;
 select * into v_cash from public.accounts where id=p_account_id for update;
 if not found or not v_cash.is_active or v_cash.account_type not in ('cash','bank') or v_cash.currency<>'EGP' or (v_cash.project_id is not null and v_cash.project_id<>v_unit.project_id) then raise exception 'اختر خزينة أو بنكًا نشطًا بالجنيه المصري وضمن نطاق المشروع'; end if;
 select * into v_liability from public.accounts where project_id=v_unit.project_id and account_type='liability' and normal_balance='credit' and account_category='unit_reservation_deposits' and currency='EGP' and is_active order by created_at limit 1 for update;
 if not found then raise exception 'أنشئ حساب التزامات مرتبطًا بالمشروع، وطبيعة الرصيد دائن، وفئة الحساب unit_reservation_deposits'; end if;
 v_description:='تحصيل عربون حجز وحدة '||v_unit.unit_code||' - '||v_res.customer_name;
 insert into public.transactions(transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,request_id)
 values('transfer',p_amount,coalesce(p_receipt_date,now()),v_description,v_unit.project_id,null,v_liability.id,v_cash.id,p_request_id) returning id into v_tx_id;
 insert into public.journal_entries(entry_date,description,status,transaction_id) values(coalesce(p_receipt_date,now()),v_description,'draft',v_tx_id) returning id into v_entry_id;
 insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description) values(v_entry_id,v_cash.id,p_amount,0,v_description),(v_entry_id,v_liability.id,0,p_amount,v_description);
 update public.journal_entries set status='posted' where id=v_entry_id and status='draft';
 if not found then raise exception 'فشل ترحيل قيد عربون الحجز'; end if;
 insert into public.unit_reservation_deposits(reservation_id,account_id,liability_account_id,amount,receipt_date,notes,request_id,transaction_id,created_by)
 values(p_reservation_id,v_cash.id,v_liability.id,p_amount,coalesce(p_receipt_date,now()),nullif(btrim(p_notes),''),p_request_id,v_tx_id,auth.uid()) returning id into v_deposit_id;
 return v_deposit_id;
end;
$function$
;


-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_unit_reservation_deposit_refund(p_deposit_id uuid, p_account_id uuid, p_amount numeric, p_refund_date timestamp with time zone, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_deposit public.unit_reservation_deposits%rowtype;
 v_res public.unit_reservations%rowtype;
 v_unit public.project_units%rowtype;
 v_cash public.accounts%rowtype;
 v_liability public.accounts%rowtype;
 v_existing public.unit_reservation_deposit_refunds%rowtype;
 v_refunded numeric(18,2);
 v_liability_balance numeric(18,2);
 v_cash_balance numeric(18,2);
 v_tx_id uuid;
 v_entry_id uuid;
 v_refund_id uuid;
 v_description text;
 v_reservation_id uuid;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح برد عربون الحجز'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 or p_deposit_id is null or p_account_id is null then raise exception 'بيانات رد العربون غير مكتملة'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-reservation-deposit-refund:'||p_request_id::text,0));
 select * into v_existing from public.unit_reservation_deposit_refunds where request_id=p_request_id;
 if found then
  if v_existing.deposit_id is distinct from p_deposit_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لعملية رد مختلفة'; end if;
  return v_existing.id;
 end if;
 if exists(select 1 from public.transactions where request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if;
 select reservation_id into v_reservation_id from public.unit_reservation_deposits where id=p_deposit_id;
 if not found then raise exception 'إيصال العربون غير موجود'; end if;
 select * into v_res from public.unit_reservations where id=v_reservation_id for update;
 if not found or v_res.status='converted' then raise exception 'لا يمكن رد عربون حجز تم تحويله إلى عقد بيع'; end if;
 select * into v_deposit from public.unit_reservation_deposits where id=p_deposit_id for update;
 if not found then raise exception 'إيصال العربون غير موجود'; end if;
 select * into v_unit from public.project_units where id=v_res.unit_id;
 if not found then raise exception 'الوحدة غير موجودة'; end if;
 select coalesce(sum(r.amount),0) into v_refunded from public.unit_reservation_deposit_refunds r where r.deposit_id=p_deposit_id;
 if p_amount>greatest(v_deposit.amount-v_refunded,0) then raise exception 'مبلغ الرد يتجاوز المتبقي من هذا العربون: %',greatest(v_deposit.amount-v_refunded,0); end if;
 select * into v_cash from public.accounts where id=p_account_id for update;
 if not found or not v_cash.is_active or v_cash.account_type not in ('cash','bank') or v_cash.currency<>'EGP' or (v_cash.project_id is not null and v_cash.project_id<>v_unit.project_id) then raise exception 'اختر خزينة أو بنكًا نشطًا بالجنيه المصري وضمن نطاق المشروع'; end if;
 select * into v_liability from public.accounts where id=v_deposit.liability_account_id and is_active for update;
 if not found or v_liability.account_type<>'liability' or v_liability.normal_balance<>'credit' or v_liability.project_id is distinct from v_unit.project_id or v_liability.currency<>'EGP' then raise exception 'حساب التزام العربون غير صالح أو غير نشط'; end if;
 select v_liability.opening_balance+coalesce(sum(jl.credit-jl.debit),0) into v_liability_balance from public.journal_lines jl join public.journal_entries je on je.id=jl.journal_entry_id where jl.account_id=v_liability.id and je.status='posted';
 if v_liability_balance<p_amount then raise exception 'رصيد التزام العربون غير كافٍ للرد'; end if;
 select v_cash.opening_balance+coalesce(sum(jl.debit-jl.credit),0) into v_cash_balance from public.journal_lines jl join public.journal_entries je on je.id=jl.journal_entry_id where jl.account_id=v_cash.id and je.status='posted';
 if v_cash_balance<p_amount then raise exception 'رصيد الخزينة أو البنك غير كافٍ للرد'; end if;
 v_description:='رد عربون حجز وحدة '||v_unit.unit_code||' - '||v_res.customer_name;
 insert into public.transactions(transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,request_id)
 values('transfer',p_amount,coalesce(p_refund_date,now()),v_description,v_unit.project_id,null,v_cash.id,v_liability.id,p_request_id) returning id into v_tx_id;
 insert into public.journal_entries(entry_date,description,status,transaction_id) values(coalesce(p_refund_date,now()),v_description,'draft',v_tx_id) returning id into v_entry_id;
 insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description) values(v_entry_id,v_liability.id,p_amount,0,v_description),(v_entry_id,v_cash.id,0,p_amount,v_description);
 update public.journal_entries set status='posted' where id=v_entry_id and status='draft';
 if not found then raise exception 'فشل ترحيل قيد رد العربون'; end if;
 insert into public.unit_reservation_deposit_refunds(deposit_id,account_id,amount,refund_date,notes,request_id,transaction_id,created_by)
 values(p_deposit_id,p_account_id,p_amount,coalesce(p_refund_date,now()),nullif(btrim(p_notes),''),p_request_id,v_tx_id,auth.uid()) returning id into v_refund_id;
 return v_refund_id;
end;
$function$
;


-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_unit_sale_receipt(p_sale_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_sale public.unit_sales%rowtype;
 v_unit public.project_units%rowtype;
 v_account public.accounts%rowtype;
 v_revenue_account_id uuid;
 v_existing public.unit_sale_receipts%rowtype;
 v_collected numeric(18,2);
 v_transaction_id uuid;
 v_receipt_id uuid;
 v_description text;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل تحصيلات بيع الوحدات'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ التحصيل ورقم الطلب مطلوبان'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-sale-receipt:'||p_request_id::text,0));
 select * into v_existing from public.unit_sale_receipts where request_id=p_request_id;
 if found then
  if v_existing.sale_id is distinct from p_sale_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لتحصيل مختلف'; end if;
  return v_existing.id;
 end if;
 select * into v_sale from public.unit_sales where id=p_sale_id and status='active' for update;
 if not found then raise exception 'عقد بيع الوحدة غير موجود أو ملغي'; end if;
 select * into v_unit from public.project_units where id=v_sale.unit_id;
 if not found then raise exception 'الوحدة المرتبطة بالعقد غير موجودة'; end if;
 select coalesce(sum(amount),0) into v_collected from public.unit_sale_receipts where sale_id=p_sale_id and status='completed';
 if p_amount>greatest(v_sale.sale_price-v_collected,0) then raise exception 'مبلغ التحصيل يتجاوز المتبقي على المشتري. المتبقي: %',greatest(v_sale.sale_price-v_collected,0); end if;
 select * into v_account from public.accounts where id=p_account_id for update;
 if not found or not v_account.is_active or v_account.account_type not in ('cash','bank') or v_account.currency<>'EGP' then raise exception 'اختر خزينة أو حسابًا بنكيًا نشطًا بالجنيه المصري'; end if;
 if v_account.project_id is not null and v_account.project_id<>v_unit.project_id then raise exception 'حساب التحصيل مرتبط بمشروع آخر'; end if;
 select id into v_revenue_account_id from public.accounts
 where project_id=v_unit.project_id and account_type='revenue' and currency='EGP' and is_active
 and account_name not ilike '%test%' and account_name not ilike '%تجريب%'
 order by created_at limit 1 for update;
 if v_revenue_account_id is null then raise exception 'لا يوجد حساب إيرادات نشط لهذا المشروع. أضف حساب إيرادات من قسم الحسابات أولًا'; end if;
 v_description:='تحصيل دفعة من بيع الوحدة '||v_unit.unit_code||' - '||v_sale.buyer_name;
 v_transaction_id:=public.record_and_post_transaction('income',p_amount,coalesce(p_receipt_date,now()),v_description,v_unit.project_id,null,v_revenue_account_id,p_account_id,p_request_id);
 insert into public.unit_sale_receipts(sale_id,account_id,amount,receipt_date,reference_number,notes,request_id,transaction_id)
 values(p_sale_id,p_account_id,p_amount,coalesce(p_receipt_date,now()),nullif(btrim(p_reference_number),''),nullif(btrim(p_notes),''),p_request_id,v_transaction_id)
 returning id into v_receipt_id;
 return v_receipt_id;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.reverse_investor_settlement_payment(p_payment_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_payment public.settlement_payments%ROWTYPE;
  v_transaction public.transactions%ROWTYPE;
  v_reversal_entry_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
  END IF;
  IF COALESCE(public.current_user_role(), '') <> 'owner' THEN
    RAISE EXCEPTION 'عكس صرف التسويات متاح للمالك فقط';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason)) < 3 THEN
    RAISE EXCEPTION 'يجب إدخال سبب واضح لعكس الصرف';
  END IF;

  SELECT * INTO v_payment
  FROM public.settlement_payments
  WHERE id = p_payment_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'سجل الصرف غير موجود';
  END IF;
  IF v_payment.status <> 'completed' THEN
    RAISE EXCEPTION 'عملية الصرف سبق عكسها';
  END IF;
  IF v_payment.payment_type <> 'profit_payout' THEN
    RAISE EXCEPTION 'نوع الصرف لا يدعم العكس من هذا الإجراء';
  END IF;

  SELECT * INTO v_transaction
  FROM public.transactions
  WHERE id = v_payment.transaction_id
  FOR UPDATE;
  IF NOT FOUND OR v_transaction.status <> 'active' OR v_transaction.reversal_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'الحركة المالية المرتبطة بالصرف غير نشطة أو سبق عكسها';
  END IF;

  v_reversal_entry_id := public.reverse_transaction_journal(
    v_payment.transaction_id,
    'عكس صرف تسوية: ' || btrim(p_reason)
  );

  UPDATE public.transactions
  SET status = 'cancelled',
      reversal_journal_entry_id = v_reversal_entry_id
  WHERE id = v_payment.transaction_id;

  UPDATE public.settlement_payments
  SET status = 'reversed',
      reversal_journal_entry_id = v_reversal_entry_id,
      reversed_at = now(),
      reversed_by = auth.uid(),
      reversal_reason = btrim(p_reason)
  WHERE id = p_payment_id;

  INSERT INTO public.transaction_audit_log (
    transaction_id, action, old_data, new_data, reason, performed_by
  ) VALUES (
    v_transaction.id, 'cancelled', to_jsonb(v_transaction),
    jsonb_build_object('status', 'cancelled', 'reversal_journal_entry_id', v_reversal_entry_id, 'settlement_payment_id', p_payment_id),
    btrim(p_reason), auth.uid()
  );

  RETURN v_reversal_entry_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.reverse_project_owner_closure_payment(p_payment_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_payment public.project_closure_payments%ROWTYPE;
  v_transaction public.transactions%ROWTYPE;
  v_reversal uuid;
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN
    RAISE EXCEPTION 'عكس صرف مستحقات المالك متاح للمالك فقط';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason))<3 THEN
    RAISE EXCEPTION 'يجب إدخال سبب واضح لعكس الصرف';
  END IF;
  SELECT * INTO v_payment FROM public.project_closure_payments WHERE id=p_payment_id FOR UPDATE;
  IF NOT FOUND OR v_payment.status<>'completed' THEN
    RAISE EXCEPTION 'عملية الصرف غير موجودة أو معكوسة مسبقًا';
  END IF;
  SELECT * INTO v_transaction FROM public.transactions WHERE id=v_payment.transaction_id FOR UPDATE;
  IF NOT FOUND OR v_transaction.status<>'active' OR v_transaction.reversal_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'الحركة المالية المرتبطة بالصرف غير نشطة أو سبق عكسها';
  END IF;
  v_reversal := public.reverse_transaction_journal(v_payment.transaction_id,p_reason);
  UPDATE public.transactions SET status='cancelled',reversal_journal_entry_id=v_reversal
  WHERE id=v_payment.transaction_id AND status='active';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر عكس الحركة المالية المرتبطة بالصرف'; END IF;
  UPDATE public.project_closure_payments SET status='reversed',reversal_journal_entry_id=v_reversal,
    reversed_at=now(),reversed_by=auth.uid(),reversal_reason=btrim(p_reason)
  WHERE id=p_payment_id AND status='completed';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر تحديث حالة الصرف'; END IF;
  INSERT INTO public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by)
  VALUES(v_transaction.id,'cancelled',to_jsonb(v_transaction),
    jsonb_build_object('payment_id',p_payment_id,'status','reversed','reversal_journal_entry_id',v_reversal),
    btrim(p_reason),auth.uid());
  RETURN v_reversal;
END;
$function$
;


-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.reverse_transaction_journal(p_transaction_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_transaction public.transactions%ROWTYPE;
    v_entry_id uuid;
    v_reversal_entry_id uuid;
    v_entry_count integer;
    v_line_count integer;
    v_total_debit numeric;
    v_total_credit numeric;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '')
       NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مصرح لك';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) < 3 THEN
        RAISE EXCEPTION 'يجب إدخال سبب واضح';
    END IF;

    SELECT *
    INTO v_transaction
    FROM public.transactions
    WHERE id = p_transaction_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'الحركة غير موجودة';
    END IF;

    IF v_transaction.status <> 'active'
       OR v_transaction.reversal_journal_entry_id IS NOT NULL THEN
        RAISE EXCEPTION 'الحركة غير نشطة أو تم عكسها مسبقاً';
    END IF;

    SELECT COUNT(*), (array_agg(id))[1]
    INTO v_entry_count, v_entry_id
    FROM public.journal_entries
    WHERE transaction_id = p_transaction_id;

    IF v_entry_count <> 1 THEN
        RAISE EXCEPTION 'يجب أن يكون للحركة قيد يومية واحد فقط';
    END IF;

    PERFORM 1
    FROM public.journal_entries
    WHERE id = v_entry_id
      AND status = 'posted'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'القيد الأصلي غير مرحّل';
    END IF;

    SELECT
        COUNT(*),
        COALESCE(SUM(debit), 0),
        COALESCE(SUM(credit), 0)
    INTO
        v_line_count,
        v_total_debit,
        v_total_credit
    FROM public.journal_lines
    WHERE journal_entry_id = v_entry_id;

    IF v_line_count = 0 THEN
        RAISE EXCEPTION 'القيد الأصلي لا يحتوي على سطور';
    END IF;

    IF v_total_debit <= 0
       OR v_total_credit <= 0
       OR v_total_debit <> v_total_credit THEN
        RAISE EXCEPTION
            'القيد الأصلي غير متوازن. المدين: %، الدائن: %',
            v_total_debit, v_total_credit;
    END IF;

    INSERT INTO public.journal_entries (
        entry_date,
        description,
        status,
        transaction_id
    )
    VALUES (
        now(),
        'عكس الحركة: ' || trim(p_reason),
        'draft',
        NULL
    )
    RETURNING id INTO v_reversal_entry_id;

    INSERT INTO public.journal_lines (
        journal_entry_id,
        account_id,
        debit,
        credit,
        description
    )
    SELECT
        v_reversal_entry_id,
        account_id,
        credit,
        debit,
        'عكس: ' || COALESCE(description, '')
    FROM public.journal_lines
    WHERE journal_entry_id = v_entry_id;

    UPDATE public.journal_entries
    SET status = 'posted'
    WHERE id = v_reversal_entry_id
      AND status = 'draft';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'فشل ترحيل القيد العكسي';
    END IF;

    UPDATE public.transactions
    SET reversal_journal_entry_id = v_reversal_entry_id
    WHERE id = p_transaction_id;

    RETURN v_reversal_entry_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  cmd record;
  tbl name;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        SELECT c.relname INTO tbl FROM pg_catalog.pg_class c WHERE c.oid = cmd.objid;
        EXECUTE format('alter table if exists %I.%I enable row level security', cmd.schema_name, tbl);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.set_account_normal_balance()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    NEW.normal_balance :=
        CASE
            WHEN NEW.account_type IN (
                'asset', 'cash', 'bank',
                'project_funds', 'personal'
            ) THEN 'debit'
            WHEN NEW.account_type IN (
                'liability', 'equity',
                'investor_funds', 'revenue'
            ) THEN 'credit'
            WHEN NEW.account_type = 'expense' THEN 'debit'
        END;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.sync_project_unit_sale_status()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
begin
 if tg_op='INSERT' and new.status='active' then
  update public.project_units set status='sold',updated_at=now() where id=new.unit_id;
 elsif tg_op='UPDATE' and old.status is distinct from new.status then
  if new.status='active' then
   update public.project_units set status='sold',updated_at=now() where id=new.unit_id;
  elsif new.status='cancelled' then
   update public.project_units set status='available',updated_at=now() where id=new.unit_id and status='sold';
  end if;
 end if;
 return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.sync_unit_reservation_status()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare v_unit_id uuid;
begin
 if tg_op='UPDATE' and old.unit_id is distinct from new.unit_id then
  raise exception 'لا يمكن نقل الحجز إلى وحدة أخرى؛ ألغِ الحجز وأنشئ حجزًا جديدًا';
 end if;
 v_unit_id := new.unit_id;
 if exists(select 1 from public.unit_sales s where s.unit_id=v_unit_id and s.status='active') then
  update public.project_units set status='sold',updated_at=now() where id=v_unit_id;
 elsif exists(select 1 from public.unit_reservations r where r.unit_id=v_unit_id and r.status='active') then
  update public.project_units set status='reserved',updated_at=now() where id=v_unit_id;
 else
  update public.project_units set status='available',updated_at=now() where id=v_unit_id and status<>'delivered';
 end if;
 return null;
end;
$function$
;


-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.validate_party_loss_recovery_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    recovery_row public.party_loss_ledger%ROWTYPE;
    original_row public.party_loss_ledger%ROWTYPE;
    already_recovered numeric(14,2);
BEGIN
    SELECT * INTO recovery_row
    FROM public.party_loss_ledger
    WHERE id = NEW.recovery_entry_id;

    SELECT * INTO original_row
    FROM public.party_loss_ledger
    WHERE id = NEW.original_loss_entry_id
    FOR UPDATE;

    IF recovery_row.id IS NULL OR original_row.id IS NULL THEN
        RAISE EXCEPTION 'Loss entry not found';
    END IF;

    IF recovery_row.entry_type <> 'loss_recovered'
       OR original_row.entry_type <> 'loss_created' THEN
        RAISE EXCEPTION 'Invalid loss entry types';
    END IF;

    IF recovery_row.project_id <> original_row.project_id
       OR recovery_row.party_type <> original_row.party_type
       OR recovery_row.person_id IS DISTINCT FROM original_row.person_id THEN
        RAISE EXCEPTION 'Loss entries must belong to the same party and project';
    END IF;

    SELECT COALESCE(SUM(amount), 0)
    INTO already_recovered
    FROM public.party_loss_recovery_links
    WHERE original_loss_entry_id = NEW.original_loss_entry_id
      AND id <> NEW.id;

    IF already_recovered + NEW.amount > original_row.amount THEN
        RAISE EXCEPTION 'Recovery exceeds original loss amount';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_recovery_total()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    recovery_amount numeric(14,2);
    linked_amount numeric(14,2);
BEGIN
    SELECT amount INTO recovery_amount
    FROM public.party_loss_ledger
    WHERE id = NEW.recovery_entry_id
    FOR UPDATE;

    SELECT COALESCE(SUM(amount), 0)
    INTO linked_amount
    FROM public.party_loss_recovery_links
    WHERE recovery_entry_id = NEW.recovery_entry_id
      AND id <> NEW.id;

    IF linked_amount + NEW.amount > recovery_amount THEN
        RAISE EXCEPTION 'Linked recovery exceeds recovery entry amount';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_settlement_recoveries()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.status = 'approved' THEN
        IF EXISTS (
            SELECT 1
            FROM public.party_loss_ledger r
            LEFT JOIN (
                SELECT
                    recovery_entry_id,
                    SUM(amount) AS linked_amount
                FROM public.party_loss_recovery_links
                GROUP BY recovery_entry_id
            ) l ON l.recovery_entry_id = r.id
            WHERE r.settlement_id = NEW.id
              AND r.entry_type = 'loss_recovered'
              AND COALESCE(l.linked_amount, 0) <> r.amount
        ) THEN
            RAISE EXCEPTION
                'Cannot approve settlement: recovery entries are not fully linked';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_unit_installment_allocation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  v_receipt public.unit_sale_receipts%rowtype;
  v_installment public.unit_installments%rowtype;
  v_allocated numeric(18,2);
  v_installment_allocated numeric(18,2);
begin
  select * into v_receipt
  from public.unit_sale_receipts
  where id = new.receipt_id and status = 'completed'
  for update;
  if not found then raise exception 'إيصال التحصيل غير موجود أو غير مكتمل'; end if;

  select * into v_installment
  from public.unit_installments
  where id = new.installment_id
  for update;
  if not found then raise exception 'القسط غير موجود'; end if;

  if not exists (
    select 1 from public.unit_sales s
    where s.id = v_installment.sale_id
      and s.id = v_receipt.sale_id
      and s.status = 'active'
  ) then
    raise exception 'القسط والإيصال لا يتبعان عقد البيع نفسه أو أن العقد غير نشط';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(new.receipt_id::text, 0));
  select coalesce(sum(a.amount),0) into v_allocated
  from public.unit_installment_allocations a
  where a.receipt_id = new.receipt_id
    and (tg_op <> 'UPDATE' or a.id <> new.id);

  if v_allocated + new.amount > v_receipt.amount then
    raise exception 'إجمالي توزيع الإيصال يتجاوز قيمة التحصيل';
  end if;

  select coalesce(sum(a.amount),0) into v_installment_allocated
  from public.unit_installment_allocations a
  where a.installment_id = new.installment_id
    and (tg_op <> 'UPDATE' or a.id <> new.id);

  if v_installment_allocated + new.amount > v_installment.amount then
    raise exception 'إجمالي المسدد للقسط يتجاوز قيمة القسط';
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_unit_installment_amount()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  v_sale public.unit_sales%rowtype;
  v_scheduled numeric(18,2);
begin
  select * into v_sale from public.unit_sales
  where id = new.sale_id and status = 'active'
  for update;
  if not found then raise exception 'لا يمكن جدولة أقساط لعقد غير نشط'; end if;

  perform pg_advisory_xact_lock(hashtextextended(new.sale_id::text, 1));
  select coalesce(sum(i.amount),0) into v_scheduled
  from public.unit_installments i
  where i.sale_id = new.sale_id
    and (tg_op <> 'UPDATE' or i.id <> new.id);

  if v_scheduled + new.amount > v_sale.sale_price then
    raise exception 'إجمالي الأقساط يتجاوز سعر عقد البيع';
  end if;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_unit_sale_receipt()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_sale public.unit_sales%rowtype;
 v_collected numeric(18,2);
begin
 select * into v_sale from public.unit_sales where id=new.sale_id and status='active' for update;
 if not found then raise exception 'عقد بيع الوحدة غير موجود أو ملغي'; end if;
 select coalesce(sum(amount),0) into v_collected
 from public.unit_sale_receipts
 where sale_id=new.sale_id and status='completed';
 if new.status='completed' and v_collected+new.amount>v_sale.sale_price then
  raise exception 'إجمالي التحصيلات سيتجاوز قيمة عقد البيع';
 end if;
 return new;
end;
$function$
;

