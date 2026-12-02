DO $migration$
DECLARE
  v_definition text;
  v_old text := 'where id = v_order.plan_id and active = true';
  v_new text := 'where id = v_order.plan_id';
BEGIN
  v_definition := pg_get_functiondef(
    'public.process_paymob_subscription_payment(uuid,text,text,text,bigint,text,boolean,text)'::regprocedure
  );

  IF position(v_old IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Expected Paymob plan validation was not found; refusing an unsafe migration';
  END IF;

  v_definition := replace(v_definition, v_old, v_new);
  EXECUTE v_definition;
END;
$migration$;
