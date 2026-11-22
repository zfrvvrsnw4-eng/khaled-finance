DO $$
DECLARE v_definition text;v_updated text;
v_anchor text :=
'  SELECT COALESCE(SUM(a.opening_balance+COALESCE(movement.balance,0)),0)' || chr(10) ||
'  INTO v_project_cash_available';
v_replacement text :=
'  IF EXISTS (' || chr(10) ||
'    SELECT 1 FROM public.accounts a' || chr(10) ||
'    WHERE a.project_id=p_project_id' || chr(10) ||
'      AND a.account_type IN (''project_funds'',''cash'',''bank'')' || chr(10) ||
'      AND a.currency<>''EGP''' || chr(10) ||
'  ) THEN' || chr(10) ||
'    RAISE EXCEPTION ''إقفال المشروع يتطلب توحيد عملة حسابات أموال المشروع والخزينة والبنك إلى الجنيه المصري'';' || chr(10) ||
'  END IF;' || chr(10) || chr(10) || v_anchor;
BEGIN
 SELECT pg_get_functiondef('public.close_project_after_reconciliation(uuid,uuid,date,text)'::regprocedure) INTO v_definition;
 v_updated:=replace(v_definition,v_anchor,v_replacement);
 IF v_updated=v_definition THEN RAISE EXCEPTION 'Project closure currency anchor missing'; END IF;
 EXECUTE v_updated;
END $$;