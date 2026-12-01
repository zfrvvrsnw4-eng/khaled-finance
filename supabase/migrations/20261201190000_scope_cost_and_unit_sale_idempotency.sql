-- Scope project cost and unit-sale receipt/refund idempotency by organization.
-- Replay payloads must match the stored business details.
DO $migration$
DECLARE
  v_oid oid;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT p.oid INTO v_oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='record_project_cost'
    AND pg_get_function_identity_arguments(p.oid)='p_project_id uuid, p_cost_type text, p_amount numeric, p_cost_date timestamp with time zone, p_description text, p_account_id uuid, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Project cost function not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);
  v_old:=$old$'project-cost:'||p_request_id::text$old$;
  v_new:=$new$private.require_current_organization()::text || ':project-cost:'||p_request_id::text$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Project cost lock not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$from public.project_cost_entries where request_id=p_request_id$old$;
  v_new:=$new$from public.project_cost_entries where organization_id=private.require_current_organization() and request_id=p_request_id$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Project cost lookup not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$v_existing.account_id is distinct from p_account_id then raise exception 'رقم الطلب مستخدم لتكلفة مختلفة'; end if;$old$;
  v_new:=$new$v_existing.account_id is distinct from p_account_id
     or (p_cost_date is not null and v_existing.cost_date is distinct from p_cost_date)
     or v_existing.description is distinct from p_description then
    raise exception 'رقم الطلب مستخدم لتكلفة مختلفة';
  end if;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Project cost replay guard not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;

  SELECT p.oid INTO v_oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='record_unit_sale_receipt'
    AND pg_get_function_identity_arguments(p.oid)='p_sale_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Unit sale receipt function not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);
  v_old:=$old$'unit-sale-receipt:'||p_request_id::text$old$;
  v_new:=$new$private.require_current_organization()::text || ':unit-sale-receipt:'||p_request_id::text$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Unit sale receipt lock not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$from public.unit_sale_receipts where request_id=p_request_id$old$;
  v_new:=$new$from public.unit_sale_receipts where organization_id=private.require_current_organization() and request_id=p_request_id$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Unit sale receipt lookup not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لتحصيل مختلف'; end if;$old$;
  v_new:=$new$v_existing.amount is distinct from p_amount
     or (p_receipt_date is not null and v_existing.receipt_date is distinct from p_receipt_date)
     or v_existing.reference_number is distinct from nullif(btrim(p_reference_number),'')
     or v_existing.notes is distinct from nullif(btrim(p_notes),'') then
    raise exception 'رقم الطلب مستخدم لتحصيل مختلف';
  end if;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Unit sale receipt replay guard not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;

  SELECT p.oid INTO v_oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='record_unit_sale_refund'
    AND pg_get_function_identity_arguments(p.oid)='p_receipt_id uuid, p_refund_date timestamp with time zone, p_notes text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Unit sale refund function not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);
  v_old:=$old$'unit-sale-refund:' || p_request_id::text$old$;
  v_new:=$new$private.require_current_organization()::text || ':unit-sale-refund:' || p_request_id::text$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Unit sale refund lock not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$FROM public.unit_sale_refunds WHERE request_id = p_request_id$old$;
  v_new:=$new$FROM public.unit_sale_refunds WHERE organization_id = private.require_current_organization() AND request_id = p_request_id$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Unit sale refund lookup not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  v_old:=$old$IF v_existing.receipt_id IS DISTINCT FROM p_receipt_id THEN
      RAISE EXCEPTION 'رقم الطلب مستخدم لرد مختلف';
    END IF;$old$;
  v_new:=$new$IF v_existing.receipt_id IS DISTINCT FROM p_receipt_id
       OR (p_refund_date IS NOT NULL AND v_existing.refund_date IS DISTINCT FROM p_refund_date)
       OR v_existing.notes IS DISTINCT FROM nullif(btrim(p_notes),'') THEN
      RAISE EXCEPTION 'رقم الطلب مستخدم لرد مختلف';
    END IF;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Unit sale refund replay guard not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;
END
$migration$;
