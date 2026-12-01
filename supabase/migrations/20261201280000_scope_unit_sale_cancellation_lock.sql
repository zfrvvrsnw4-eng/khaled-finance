BEGIN;

-- Keep unit-sale cancellation serialization inside the active tenant namespace.
DO $migration$
DECLARE v_oid oid; v_definition text; v_old text; v_new text;
BEGIN
  SELECT p.oid INTO v_oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='cancel_unit_sale'
    AND pg_get_function_identity_arguments(p.oid)='p_sale_id uuid, p_reason text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'cancel_unit_sale not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);
  v_old:=$old$hashtextextended('unit-sale-cancel:'||p_sale_id::text,0)$old$;
  v_new:=$new$hashtextextended(private.require_current_organization()::text || ':unit-sale-cancel:'||p_sale_id::text,0)$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Unit sale cancellation lock key not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;
END
$migration$;

COMMIT;
