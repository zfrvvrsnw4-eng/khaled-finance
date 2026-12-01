-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.can_prepare_settlement(p_settlement_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    RETURN NOT EXISTS (
        SELECT 1
        FROM public.party_loss_ledger
        WHERE settlement_id = p_settlement_id
    )
    AND NOT EXISTS (
        SELECT 1
        FROM public.settlement_payments sp
        JOIN public.settlement_allocations sa
          ON sa.id = sp.allocation_id
        WHERE sa.settlement_id = p_settlement_id
    );
END;
$function$
;

CREATE OR REPLACE FUNCTION public.cancel_transaction(p_transaction_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_transaction public.transactions%ROWTYPE;
    v_reversal_entry_id uuid;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') <> 'owner' THEN
        RAISE EXCEPTION 'إلغاء الحركات متاح للمالك فقط';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) < 3 THEN
        RAISE EXCEPTION 'يجب إدخال سبب واضح للإلغاء';
    END IF;

    SELECT *
    INTO v_transaction
    FROM public.transactions
    WHERE id = p_transaction_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'الحركة غير موجودة';
    END IF;

    IF v_transaction.status <> 'active' THEN
        RAISE EXCEPTION 'الحركة ليست نشطة أو سبق إلغاؤها';
    END IF;

    IF EXISTS (SELECT 1 FROM public.settlement_payments sp WHERE sp.transaction_id = p_transaction_id)
       OR EXISTS (SELECT 1 FROM public.project_closure_payments cp WHERE cp.transaction_id = p_transaction_id) THEN
        RAISE EXCEPTION 'لا يمكن إلغاء صرف مرتبط بتسوية من شاشة الحركات؛ يجب تنفيذ عكس صرف مخصص حتى لا يختلف رصيد المستثمر عن سجل المدفوعات';
    END IF;

    v_reversal_entry_id :=
        public.reverse_transaction_journal(
            p_transaction_id,
            p_reason
        );

    UPDATE public.transactions
    SET status = 'cancelled'
    WHERE id = p_transaction_id;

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
        'cancelled',
        to_jsonb(v_transaction),
        jsonb_build_object(
            'status', 'cancelled',
            'reversal_journal_entry_id', v_reversal_entry_id
        ),
        trim(p_reason),
        auth.uid()
    );

    RETURN v_reversal_entry_id;
END;
$function$
;
