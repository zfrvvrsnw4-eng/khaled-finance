DO $$
DECLARE v_definition text; v_updated text;
BEGIN
 SELECT pg_get_functiondef('public.record_investor_settlement_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)'::regprocedure) INTO v_definition;
 v_updated:=replace(v_definition,
 'IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN (''cash'', ''bank'') THEN',
 'IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN (''cash'', ''bank'') OR v_cash.account_name ILIKE ''%test%'' THEN');
 IF v_updated=v_definition THEN RAISE EXCEPTION 'Investor payout guard anchor missing'; END IF;
 EXECUTE v_updated;

 SELECT pg_get_functiondef('public.record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)'::regprocedure) INTO v_definition;
 v_updated:=replace(v_definition,
 'IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN (''cash'',''bank'') THEN',
 'IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN (''cash'',''bank'') OR v_cash.account_name ILIKE ''%test%'' THEN');
 IF v_updated=v_definition THEN RAISE EXCEPTION 'Owner closure payout guard anchor missing'; END IF;
 EXECUTE v_updated;
END $$;