DO $$
DECLARE
  v_definition text;
  v_updated text;
BEGIN
  SELECT pg_get_functiondef('public.record_investor_settlement_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)'::regprocedure)
  INTO v_definition;
  v_updated := replace(
    v_definition,
    'AND payment_type = ''profit_payout'';',
    'AND payment_type = ''profit_payout'' AND status = ''completed'';'
  );
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not safely locate the paid-total filter in record_investor_settlement_payment';
  END IF;
  EXECUTE v_updated;
END $$;
