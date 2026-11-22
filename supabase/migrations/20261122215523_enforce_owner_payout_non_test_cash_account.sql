DO $$
DECLARE v_definition text; v_updated text;
BEGIN
 SELECT pg_get_functiondef('public.record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)'::regprocedure) INTO v_definition;
 v_updated:=replace(v_definition,
 'v_cash.account_type NOT IN (''cash'',''bank'')',
 'v_cash.account_type NOT IN (''cash'',''bank'') OR v_cash.account_name ILIKE ''%test%''');
 IF v_updated=v_definition THEN RAISE EXCEPTION 'Owner payout test-account condition missing'; END IF;
 EXECUTE v_updated;
END $$;