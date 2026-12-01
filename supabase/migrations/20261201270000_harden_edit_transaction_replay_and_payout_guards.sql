BEGIN;

-- Make transaction-edit retries payload-identical and protect dedicated payout ledgers.
DO $migration$
DECLARE
  v_oid oid;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT p.oid INTO v_oid
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='edit_transaction'
    AND pg_get_function_identity_arguments(p.oid)='p_transaction_id uuid, p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_reason text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'edit_transaction not found'; END IF;
  v_definition:=replace(pg_get_functiondef(v_oid),chr(13),'');

  v_old:=$old$    IF FOUND THEN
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
    END IF;$old$;
  v_new:=$new$    IF FOUND THEN
        SELECT * INTO v_replacement
        FROM public.transactions
        WHERE id = v_existing_id
          AND organization_id = private.require_current_organization();
        IF NOT FOUND THEN
            RAISE EXCEPTION 'رقم طلب التعديل مرتبط بحركة غير موجودة في المؤسسة الحالية';
        END IF;

        SELECT id
        INTO v_audit_id
        FROM public.transaction_audit_log
        WHERE transaction_id = p_transaction_id
          AND action = 'edited'
          AND new_data->>'request_id' = p_request_id::text
          AND new_data->>'replacement_transaction_id' = v_existing_id::text
          AND reason = trim(p_reason);

        IF FOUND
           AND v_replacement.transaction_type IS NOT DISTINCT FROM p_transaction_type
           AND v_replacement.amount IS NOT DISTINCT FROM p_amount
           AND (p_transaction_date IS NULL OR v_replacement.transaction_date IS NOT DISTINCT FROM p_transaction_date)
           AND v_replacement.description IS NOT DISTINCT FROM p_description
           AND v_replacement.project_id IS NOT DISTINCT FROM p_project_id
           AND v_replacement.person_id IS NOT DISTINCT FROM p_person_id
           AND v_replacement.from_account_id IS NOT DISTINCT FROM p_from_account_id
           AND v_replacement.to_account_id IS NOT DISTINCT FROM p_to_account_id THEN
            RETURN v_existing_id;
        END IF;

        RAISE EXCEPTION 'رقم الطلب مستخدم في عملية تعديل مختلفة أو ببيانات مختلفة';
    END IF;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Edit replay block not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$WHERE id = p_transaction_id
    FOR UPDATE;$old$;
  v_new:=$new$WHERE id = p_transaction_id
      AND organization_id = private.require_current_organization()
    FOR UPDATE;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Original transaction lock not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$IF EXISTS (SELECT 1 FROM public.settlement_payments sp WHERE sp.transaction_id = p_transaction_id) OR EXISTS (SELECT 1 FROM public.project_closure_payments cp WHERE cp.transaction_id = p_transaction_id) THEN$old$;
  v_new:=$new$IF EXISTS (SELECT 1 FROM public.settlement_payments sp WHERE sp.transaction_id = p_transaction_id AND sp.organization_id = private.require_current_organization())
       OR EXISTS (SELECT 1 FROM public.project_closure_payments cp WHERE cp.transaction_id = p_transaction_id AND cp.organization_id = private.require_current_organization())
       OR EXISTS (SELECT 1 FROM public.project_owner_capital_closure_payments op WHERE op.transaction_id = p_transaction_id AND op.organization_id = private.require_current_organization()) THEN$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Dedicated payout edit protection not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$WHERE id = p_transaction_id AND status = 'active';$old$;
  v_new:=$new$WHERE id = p_transaction_id AND organization_id = private.require_current_organization() AND status = 'active';$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Original transaction status update not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$UPDATE public.transactions SET replaced_by_transaction_id = v_replacement_id WHERE id = p_transaction_id AND status = 'superseded';$old$;
  v_new:=$new$UPDATE public.transactions SET replaced_by_transaction_id = v_replacement_id
    WHERE id = p_transaction_id AND organization_id = private.require_current_organization() AND status = 'superseded';$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Original transaction replacement link update not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$WHERE id = v_replacement_id;$old$;
  v_new:=$new$WHERE id = v_replacement_id AND organization_id = private.require_current_organization();$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Replacement transaction lookup not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;
END
$migration$;

COMMIT;
