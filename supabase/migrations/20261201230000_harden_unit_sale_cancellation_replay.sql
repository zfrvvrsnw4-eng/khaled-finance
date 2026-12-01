-- Make unit sale cancellation retries idempotent only for the exact same request payload.
DO $migration$
DECLARE
  v_oid oid;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT p.oid INTO v_oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='cancel_unit_sale'
    AND pg_get_function_identity_arguments(p.oid)='p_sale_id uuid, p_reason text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Unit sale cancellation function not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);
  v_old:=$old$SELECT * INTO old_cancel FROM public.unit_sale_cancellations WHERE sale_id=p_sale_id;
 IF FOUND THEN RETURN old_cancel.id; END IF;$old$;
  v_new:=$new$SELECT * INTO old_cancel
 FROM public.unit_sale_cancellations
 WHERE organization_id=private.require_current_organization() AND sale_id=p_sale_id;
 IF FOUND THEN
  IF old_cancel.request_id IS DISTINCT FROM p_request_id
     OR old_cancel.reason IS DISTINCT FROM btrim(p_reason) THEN
   RAISE EXCEPTION 'تم إلغاء عقد البيع مسبقًا بطلب مختلف؛ لا يمكن إعادة استخدامه ببيانات أخرى';
  END IF;
  RETURN old_cancel.id;
 END IF;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Unit sale cancellation replay block not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;
END
$migration$;
