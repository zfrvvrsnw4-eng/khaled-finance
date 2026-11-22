DO $$
DECLARE
  v_definition text;
  v_updated text;
  v_var_anchor text := '    v_available_balance numeric;';
  v_check_anchor text := '            IF v_available_balance < p_amount THEN';
  v_check_replacement text :=
    '            SELECT COALESCE(SUM(CASE WHEN t.transaction_type = ''investment'' THEN t.amount WHEN t.transaction_type = ''withdrawal'' THEN -t.amount ELSE 0 END), 0)' || chr(10) ||
    '            INTO v_person_available_capital' || chr(10) ||
    '            FROM public.transactions t' || chr(10) ||
    '            WHERE t.project_id = p_project_id' || chr(10) ||
    '              AND t.person_id = p_person_id' || chr(10) ||
    '              AND t.status = ''active''' || chr(10) ||
    '              AND t.transaction_type IN (''investment'', ''withdrawal'');' || chr(10) ||
    '            IF v_person_available_capital < p_amount THEN' || chr(10) ||
    '                RAISE EXCEPTION ''رصيد رأس مال المستثمر غير كافٍ. المتاح: %، المطلوب: %'', v_person_available_capital, p_amount;' || chr(10) ||
    '            END IF;' || chr(10) ||
    v_check_anchor;
BEGIN
  SELECT pg_get_functiondef('public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid)'::regprocedure)
  INTO v_definition;
  v_updated := replace(v_definition, v_var_anchor, v_var_anchor || chr(10) || '    v_person_available_capital numeric;');
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not add investor capital balance variable';
  END IF;
  v_definition := v_updated;
  v_updated := replace(v_definition, v_check_anchor, v_check_replacement);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not add investor-specific withdrawal validation';
  END IF;
  EXECUTE v_updated;
END $$;
