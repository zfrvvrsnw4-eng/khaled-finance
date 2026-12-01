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
