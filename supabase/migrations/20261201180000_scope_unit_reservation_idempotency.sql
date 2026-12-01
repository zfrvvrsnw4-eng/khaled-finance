-- Scope reservation deposit/refund idempotency to the active organization
-- and reject replay payload changes.
DO $migration$
DECLARE
  v_oid oid;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT p.oid INTO v_oid
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='record_unit_reservation_deposit'
    AND pg_get_function_identity_arguments(p.oid)=
      'p_reservation_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_notes text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Reservation deposit function not found'; END IF;
  v_definition := pg_get_functiondef(v_oid);

  v_old := $old$ perform pg_advisory_xact_lock(hashtextextended('unit-reservation-deposit:'||p_request_id::text,0)); $old$;
  v_new := $new$ perform pg_advisory_xact_lock(hashtextextended(private.require_current_organization()::text || ':unit-reservation-deposit:'||p_request_id::text,0)); $new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Deposit lock fragment not found'; END IF;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := $old$ select * into v_existing from public.unit_reservation_deposits where request_id=p_request_id; $old$;
  v_new := $new$ select * into v_existing from public.unit_reservation_deposits where organization_id=private.require_current_organization() and request_id=p_request_id; $new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Deposit lookup fragment not found'; END IF;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := $old$ if v_existing.reservation_id is distinct from p_reservation_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لعربون مختلف'; end if; $old$;
  v_new := $new$ if v_existing.reservation_id is distinct from p_reservation_id
     or v_existing.account_id is distinct from p_account_id
     or v_existing.amount is distinct from p_amount
     or (p_receipt_date is not null and v_existing.receipt_date is distinct from p_receipt_date)
     or v_existing.notes is distinct from nullif(btrim(p_notes),'') then
    raise exception 'رقم الطلب مستخدم لعربون مختلف';
  end if; $new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Deposit replay guard fragment not found'; END IF;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := $old$ if exists(select 1 from public.transactions where request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if; $old$;
  v_new := $new$ if exists(select 1 from public.transactions where organization_id=private.require_current_organization() and request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if; $new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Deposit transaction request lookup fragment not found'; END IF;
  v_definition := replace(v_definition,v_old,v_new);
  EXECUTE v_definition;

  SELECT p.oid INTO v_oid
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='private' AND p.proname='record_unit_reservation_deposit_refund'
    AND pg_get_function_identity_arguments(p.oid)=
      'p_deposit_id uuid, p_account_id uuid, p_amount numeric, p_refund_date timestamp with time zone, p_notes text, p_request_id uuid';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Reservation deposit refund function not found'; END IF;
  v_definition := pg_get_functiondef(v_oid);

  v_old := $old$ perform pg_advisory_xact_lock(hashtextextended('unit-reservation-deposit-refund:'||p_request_id::text,0)); $old$;
  v_new := $new$ perform pg_advisory_xact_lock(hashtextextended(private.require_current_organization()::text || ':unit-reservation-deposit-refund:'||p_request_id::text,0)); $new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Refund lock fragment not found'; END IF;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := $old$ select * into v_existing from public.unit_reservation_deposit_refunds where request_id=p_request_id; $old$;
  v_new := $new$ select * into v_existing from public.unit_reservation_deposit_refunds where organization_id=private.require_current_organization() and request_id=p_request_id; $new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Refund lookup fragment not found'; END IF;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := $old$ if v_existing.deposit_id is distinct from p_deposit_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لعملية رد مختلفة'; end if; $old$;
  v_new := $new$ if v_existing.deposit_id is distinct from p_deposit_id
     or v_existing.account_id is distinct from p_account_id
     or v_existing.amount is distinct from p_amount
     or (p_refund_date is not null and v_existing.refund_date is distinct from p_refund_date)
     or v_existing.notes is distinct from nullif(btrim(p_notes),'') then
    raise exception 'رقم الطلب مستخدم لعملية رد مختلفة';
  end if; $new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Refund replay guard fragment not found'; END IF;
  v_definition := replace(v_definition,v_old,v_new);

  v_old := $old$ if exists(select 1 from public.transactions where request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if; $old$;
  v_new := $new$ if exists(select 1 from public.transactions where organization_id=private.require_current_organization() and request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if; $new$;
  IF position(v_old in v_definition)=0 THEN RAISE EXCEPTION 'Refund transaction request lookup fragment not found'; END IF;
  v_definition := replace(v_definition,v_old,v_new);
  EXECUTE v_definition;
END
$migration$;
