DO $$
DECLARE
  v_definition text;
  v_updated text;
  v_anchor text := '    v_replacement_id :=';
  v_insert text :=
    '    UPDATE public.transactions' || chr(10) ||
    '    SET status = ''superseded''' || chr(10) ||
    '    WHERE id = p_transaction_id AND status = ''active'';' || chr(10) ||
    '    IF NOT FOUND THEN' || chr(10) ||
    '        RAISE EXCEPTION ''تعذر تحديث حالة الحركة الأصلية'';' || chr(10) ||
    '    END IF;' || chr(10) || chr(10) ||
    '    v_replacement_id :=';
  v_pattern text := 'UPDATE public\.transactions\s+SET\s+status = ''superseded'',\s+replaced_by_transaction_id = v_replacement_id\s+WHERE id = p_transaction_id\s+AND status = ''active'';';
  v_replacement text := 'UPDATE public.transactions SET replaced_by_transaction_id = v_replacement_id WHERE id = p_transaction_id AND status = ''superseded'';';
BEGIN
  SELECT pg_get_functiondef('public.edit_transaction(uuid,text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,text,uuid)'::regprocedure)
  INTO v_definition;
  v_updated := replace(v_definition, v_anchor, v_insert);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not move original transaction status update before replacement';
  END IF;
  v_definition := v_updated;
  v_updated := regexp_replace(v_definition, v_pattern, v_replacement, '');
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not update transaction edit completion step';
  END IF;
  EXECUTE v_updated;
END $$;
