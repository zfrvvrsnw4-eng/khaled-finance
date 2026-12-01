-- Add explicit active-organization predicates to dedicated payout reversal routines.
DO $migration$
DECLARE
  v_oid oid;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT p.oid INTO v_oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='reverse_investor_settlement_payment'
    AND pg_get_function_identity_arguments(p.oid)='p_payment_id uuid, p_reason text';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Investor payout reversal function not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);
  v_old:=$old$WHERE id = p_payment_id
  FOR UPDATE;$old$;
  v_new:=$new$WHERE id = p_payment_id
    AND organization_id = private.require_current_organization()
  FOR UPDATE;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Investor payment lock query not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$WHERE id = v_payment.transaction_id
  FOR UPDATE;$old$;
  v_new:=$new$WHERE id = v_payment.transaction_id
    AND organization_id = private.require_current_organization()
  FOR UPDATE;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Investor transaction lock query not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$WHERE id = v_payment.transaction_id;$old$;
  v_new:=$new$WHERE id = v_payment.transaction_id
    AND organization_id = private.require_current_organization();$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Investor transaction update not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$WHERE id = p_payment_id;$old$;
  v_new:=$new$WHERE id = p_payment_id
    AND organization_id = private.require_current_organization();$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Investor payment update not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;

  SELECT p.oid INTO v_oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='reverse_project_owner_closure_payment'
    AND pg_get_function_identity_arguments(p.oid)='p_payment_id uuid, p_reason text';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Project owner closure reversal function not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);
  v_old:=$old$WHERE id=p_payment_id FOR UPDATE;$old$;
  v_new:=$new$WHERE id=p_payment_id
    AND organization_id=private.require_current_organization() FOR UPDATE;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Owner closure payment lock query not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$WHERE id=v_payment.transaction_id FOR UPDATE;$old$;
  v_new:=$new$WHERE id=v_payment.transaction_id
    AND organization_id=private.require_current_organization() FOR UPDATE;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Owner closure transaction lock query not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$WHERE id=v_payment.transaction_id AND status='active';$old$;
  v_new:=$new$WHERE id=v_payment.transaction_id
    AND organization_id=private.require_current_organization() AND status='active';$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Owner closure transaction update not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$WHERE id=p_payment_id AND status='completed';$old$;
  v_new:=$new$WHERE id=p_payment_id
    AND organization_id=private.require_current_organization() AND status='completed';$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Owner closure payment update not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;
END
$migration$;
