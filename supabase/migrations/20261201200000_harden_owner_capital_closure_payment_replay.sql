-- Correct organization-scoped idempotency and replay payload validation for
-- owner-capital closure profit payments.
DO $migration$
DECLARE
  v_oid oid;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT p.oid INTO v_oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='record_project_owner_capital_closure_payment'
    AND pg_get_function_identity_arguments(p.oid)='p_closure_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Owner capital closure payment function not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);

  v_old:=$old$'owner-capital-closure-payment:'||p_request_id::text$old$;
  v_new:=$new$v_org_id::text || ':owner-capital-closure-payment:'||p_request_id::text$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Owner capital closure payment lock not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$or v_existing.payment_date is distinct from coalesce(p_payment_date,now())$old$;
  v_new:=$new$or (p_payment_date is not null and v_existing.payment_date is distinct from p_payment_date)
       or v_existing.reference_number is distinct from nullif(btrim(p_reference_number),'')
       or v_existing.notes is distinct from nullif(btrim(p_notes),'')$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Owner capital closure payment replay guard not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;
END
$migration$;
