BEGIN;

-- Harden inventory movement idempotency and tenant-scope project final-close locks.
DO $migration$
DECLARE
  v_oid oid;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  -- Inventory: same organization/request ID must only replay an identical payload.
  SELECT p.oid INTO v_oid
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='record_commercial_stock_movement'
    AND pg_get_function_identity_arguments(p.oid)='p_product_id uuid, p_warehouse_id uuid, p_project_id uuid, p_movement_type text, p_quantity numeric, p_unit_cost numeric, p_movement_date timestamp with time zone, p_reference text, p_notes text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Stock movement function not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);

  v_old:=$old$v_existing_id uuid;$old$;
  v_new:=$new$v_existing_id uuid;
  v_existing public.commercial_stock_movements%rowtype;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Stock existing ID declaration not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$select id into v_existing_id from public.commercial_stock_movements
    where organization_id = v_org_id and request_id = p_request_id;
  if v_existing_id is not null then return v_existing_id; end if;

  perform pg_advisory_xact_lock(hashtextextended(p_product_id::text || ':' || p_warehouse_id::text, 0));$old$;
  v_new:=$new$perform pg_advisory_xact_lock(hashtextextended(v_org_id::text || ':stock-request:' || p_request_id::text, 0));
  select * into v_existing from public.commercial_stock_movements
    where organization_id = v_org_id and request_id = p_request_id
    for update;
  if found then
    if v_existing.product_id is distinct from p_product_id
       or v_existing.warehouse_id is distinct from p_warehouse_id
       or v_existing.project_id is distinct from p_project_id
       or v_existing.movement_type is distinct from p_movement_type
       or v_existing.quantity is distinct from round(p_quantity, 3)
       or (p_movement_type in ('opening','purchase','adjustment_in','customer_return')
           and v_existing.unit_cost is distinct from round(p_unit_cost, 2))
       or (p_movement_date is not null and v_existing.movement_date is distinct from p_movement_date)
       or v_existing.reference is distinct from nullif(trim(p_reference), '')
       or v_existing.notes is distinct from nullif(trim(p_notes), '') then
      raise exception 'Request ID already used for a different stock movement' using errcode='23505';
    end if;
    return v_existing.id;
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_org_id::text || ':stock-item:' || p_product_id::text || ':' || p_warehouse_id::text, 0));$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Stock idempotency block not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$exception when unique_violation then
  select id into v_existing_id from public.commercial_stock_movements
    where organization_id = private.current_organization_id() and request_id = p_request_id;
  if v_existing_id is not null then return v_existing_id; end if;
  raise;$old$;
  v_new:=$new$exception when unique_violation then
  raise;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Stock unique-violation fallback not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;

  -- Final close: tenant-scope advisory locks and row selection, and compare notes on replay.
  SELECT p.oid INTO v_oid
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='close_project_with_automatic_payouts'
    AND pg_get_function_identity_arguments(p.oid)='p_project_id uuid, p_final_settlement_id uuid, p_closing_date date, p_notes text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Automatic project close function not found'; END IF;
  v_definition:=pg_get_functiondef(v_oid);

  v_old:=$old$v_closure_id uuid;$old$;
  v_new:=$new$v_closure_id uuid;
  v_org_id uuid;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Project close org variable insertion point not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$PERFORM private.require_financial_record_org('project_settlements',p_final_settlement_id);
  PERFORM pg_advisory_xact_lock(hashtextextended('project-auto-close:'||p_project_id::text,0));
  PERFORM pg_advisory_xact_lock(hashtextextended('project-auto-close-request:'||p_request_id::text,0));$old$;
  v_new:=$new$PERFORM private.require_financial_record_org('project_settlements',p_final_settlement_id);
  v_org_id := private.require_current_organization();
  PERFORM pg_advisory_xact_lock(hashtextextended(v_org_id::text || ':project-auto-close:'||p_project_id::text,0));
  PERFORM pg_advisory_xact_lock(hashtextextended(v_org_id::text || ':project-auto-close-request:'||p_request_id::text,0));$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Project close advisory lock block not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$WHERE id=p_project_id
  FOR UPDATE;$old$;
  v_new:=$new$WHERE id=p_project_id AND organization_id=v_org_id
  FOR UPDATE;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Project close project row lock not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$WHERE id=p_final_settlement_id AND project_id=p_project_id
  FOR UPDATE;$old$;
  v_new:=$new$WHERE id=p_final_settlement_id AND project_id=p_project_id AND organization_id=v_org_id
  FOR UPDATE;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Project close settlement row lock not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$WHERE project_id=p_project_id
  FOR UPDATE;$old$;
  v_new:=$new$WHERE project_id=p_project_id AND organization_id=v_org_id
  FOR UPDATE;$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Project close existing closure lookup not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);

  v_old:=$old$IF v_closure.final_settlement_id IS DISTINCT FROM p_final_settlement_id
       OR v_closure.closing_date IS DISTINCT FROM p_closing_date THEN$old$;
  v_new:=$new$IF v_closure.final_settlement_id IS DISTINCT FROM p_final_settlement_id
       OR v_closure.closing_date IS DISTINCT FROM p_closing_date
       OR v_closure.notes IS DISTINCT FROM NULLIF(btrim(p_notes), '') THEN$new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Project close replay payload comparison not found'; END IF;
  v_definition:=replace(v_definition,v_old,v_new);
  EXECUTE v_definition;
END
$migration$;

COMMIT;
