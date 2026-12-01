-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.current_user_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT role
    FROM public.user_profiles
    WHERE user_id = (SELECT auth.uid())
    LIMIT 1;
$function$
;

CREATE OR REPLACE FUNCTION public.edit_transaction(p_transaction_id uuid, p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_reason text, p_request_id uuid)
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
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '')
       NOT IN ('owner', 'operator') THEN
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
        hashtextextended(p_request_id::text, 0)
    );

    SELECT id
    INTO v_existing_id
    FROM public.transactions
    WHERE request_id = p_request_id;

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

CREATE OR REPLACE FUNCTION public.get_party_loss_balance(p_project_id uuid, p_party_type text, p_person_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(total_losses numeric, total_recovered numeric, remaining_loss numeric)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
  WITH losses AS (
    SELECT COALESCE(SUM(l.amount),0) AS total
    FROM public.party_loss_ledger l
    JOIN public.project_settlements s ON s.id=l.settlement_id
    WHERE l.project_id=p_project_id
      AND l.party_type=p_party_type
      AND l.person_id IS NOT DISTINCT FROM p_person_id
      AND l.entry_type='loss_created'
      AND s.status='approved'
  ),
  recoveries AS (
    SELECT COALESCE(SUM(link.amount),0) AS total
    FROM public.party_loss_recovery_links link
    JOIN public.party_loss_ledger recovery ON recovery.id=link.recovery_entry_id
    JOIN public.project_settlements recovery_settlement ON recovery_settlement.id=recovery.settlement_id
    JOIN public.party_loss_ledger original ON original.id=link.original_loss_entry_id
    JOIN public.project_settlements original_settlement ON original_settlement.id=original.settlement_id
    WHERE original.project_id=p_project_id
      AND original.party_type=p_party_type
      AND original.person_id IS NOT DISTINCT FROM p_person_id
      AND original.entry_type='loss_created'
      AND recovery.entry_type='loss_recovered'
      AND recovery_settlement.status='approved'
      AND original_settlement.status='approved'
  )
  SELECT losses.total,recoveries.total,GREATEST(losses.total-recoveries.total,0)
  FROM losses,recoveries;
$function$
;

CREATE OR REPLACE FUNCTION public.get_party_opening_loss(p_project_id uuid, p_party_type text, p_person_id uuid, p_period_start date)
 RETURNS numeric
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
    SELECT GREATEST(
        COALESCE((
            SELECT SUM(l.amount)
            FROM public.party_loss_ledger l
            JOIN public.project_settlements s
              ON s.id = l.settlement_id
            WHERE l.project_id = p_project_id
              AND l.party_type = p_party_type
              AND l.person_id IS NOT DISTINCT FROM p_person_id
              AND l.entry_type = 'loss_created'
              AND s.status = 'approved'
              AND s.period_end < p_period_start
        ), 0)
        -
        COALESCE((
            SELECT SUM(link.amount)
            FROM public.party_loss_recovery_links link
            JOIN public.party_loss_ledger recovery
              ON recovery.id = link.recovery_entry_id
            JOIN public.project_settlements s
              ON s.id = recovery.settlement_id
            WHERE recovery.project_id = p_project_id
              AND recovery.party_type = p_party_type
              AND recovery.person_id IS NOT DISTINCT FROM p_person_id
              AND recovery.entry_type = 'loss_recovered'
              AND s.status = 'approved'
              AND s.period_end < p_period_start
        ), 0),
        0
    );
$function$
;
