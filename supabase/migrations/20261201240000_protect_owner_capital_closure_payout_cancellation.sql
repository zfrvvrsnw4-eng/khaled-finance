-- Prevent generic transaction cancellation from bypassing the dedicated
-- reversal workflow for the newer owner-capital closure payout ledger.
DO $migration$
DECLARE
  v_oid oid;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT p.oid INTO v_oid
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='cancel_transaction'
    AND pg_get_function_identity_arguments(p.oid)='p_transaction_id uuid, p_reason text';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'cancel_transaction not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);

  v_old:=$old$WHERE id = p_transaction_id
    FOR UPDATE;$old$;
  v_new:=$new$WHERE id = p_transaction_id
      AND organization_id = private.require_current_organization()
    FOR UPDATE;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Transaction select block not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$OR EXISTS (SELECT 1 FROM public.project_closure_payments cp WHERE cp.transaction_id = p_transaction_id) THEN$old$;
  v_new:=$new$OR EXISTS (SELECT 1 FROM public.project_closure_payments cp WHERE cp.transaction_id = p_transaction_id)
       OR EXISTS (SELECT 1 FROM public.project_owner_capital_closure_payments op
                  WHERE op.transaction_id = p_transaction_id
                    AND op.organization_id = private.require_current_organization()) THEN$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Dedicated payout protection block not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$WHERE id = p_transaction_id;$old$;
  v_new:=$new$WHERE id = p_transaction_id
      AND organization_id = private.require_current_organization();$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Transaction update block not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  EXECUTE v_definition;
END
$migration$;
