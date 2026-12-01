-- Make idempotent payment replays reject payload changes.
-- A NULL payment_date means "use the server timestamp"; on replay it is
-- intentionally not compared because the original server timestamp is stored.
DO $migration$
DECLARE
  v_oid oid;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT p.oid INTO v_oid
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'private'
    AND p.proname = 'record_investor_settlement_payment'
    AND pg_get_function_identity_arguments(p.oid) =
      'p_allocation_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid';
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'Expected investor settlement payment function not found';
  END IF;

  v_definition := pg_get_functiondef(v_oid);
  v_old := $old$
    IF v_existing.allocation_id IS DISTINCT FROM p_allocation_id
       OR v_existing.account_id IS DISTINCT FROM p_account_id
       OR v_existing.amount IS DISTINCT FROM p_amount
       OR v_existing.payment_type IS DISTINCT FROM 'profit_payout'
    THEN
      RAISE EXCEPTION 'رقم طلب الدفع مستخدم لعملية مختلفة';
    END IF;
$old$;
  v_new := $new$
    IF v_existing.allocation_id IS DISTINCT FROM p_allocation_id
       OR v_existing.account_id IS DISTINCT FROM p_account_id
       OR v_existing.amount IS DISTINCT FROM p_amount
       OR v_existing.payment_type IS DISTINCT FROM 'profit_payout'
       OR (p_payment_date IS NOT NULL AND v_existing.payment_date IS DISTINCT FROM p_payment_date)
       OR v_existing.reference_number IS DISTINCT FROM NULLIF(btrim(p_reference_number), '')
       OR v_existing.notes IS DISTINCT FROM NULLIF(btrim(p_notes), '')
    THEN
      RAISE EXCEPTION 'رقم طلب الدفع مستخدم لعملية مختلفة';
    END IF;
$new$;
  IF length(v_definition) - length(replace(v_definition, v_old, '')) <> length(v_old) THEN
    RAISE EXCEPTION 'Investor payment replay guard did not match exactly once';
  END IF;
  EXECUTE replace(v_definition, v_old, v_new);

  SELECT p.oid INTO v_oid
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'private'
    AND p.proname = 'record_project_owner_closure_payment'
    AND pg_get_function_identity_arguments(p.oid) =
      'p_closure_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid';
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'Expected project owner closure payment function not found';
  END IF;

  v_definition := pg_get_functiondef(v_oid);
  v_old := $old$
 IF FOUND THEN
  IF v_existing.closure_id IS DISTINCT FROM p_closure_id OR v_existing.account_id IS DISTINCT FROM p_account_id OR v_existing.amount IS DISTINCT FROM p_amount THEN
   RAISE EXCEPTION 'رقم طلب الصرف مستخدم لعملية مختلفة';
  END IF;
  RETURN v_existing.id;
 END IF;
$old$;
  v_new := $new$
 IF FOUND THEN
  IF v_existing.closure_id IS DISTINCT FROM p_closure_id
     OR v_existing.account_id IS DISTINCT FROM p_account_id
     OR v_existing.amount IS DISTINCT FROM p_amount
     OR (p_payment_date IS NOT NULL AND v_existing.payment_date IS DISTINCT FROM p_payment_date)
     OR v_existing.reference_number IS DISTINCT FROM NULLIF(btrim(p_reference_number), '')
     OR v_existing.notes IS DISTINCT FROM NULLIF(btrim(p_notes), '') THEN
   RAISE EXCEPTION 'رقم طلب الصرف مستخدم لعملية مختلفة';
  END IF;
  RETURN v_existing.id;
 END IF;
$new$;
  IF length(v_definition) - length(replace(v_definition, v_old, '')) <> length(v_old) THEN
    RAISE EXCEPTION 'Owner closure payment replay guard did not match exactly once';
  END IF;
  EXECUTE replace(v_definition, v_old, v_new);
END
$migration$;
