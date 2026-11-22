DO $$
DECLARE
  v_definition text;
  v_updated text;
  v_anchor text := '            SELECT COALESCE(SUM(CASE WHEN t.transaction_type';
  v_replacement text :=
    '            PERFORM pg_advisory_xact_lock(hashtextextended(''investor-capital:'' || p_project_id::text || '':'' || p_person_id::text, 0));' || chr(10) ||
    v_anchor;
BEGIN
  SELECT pg_get_functiondef('public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid)'::regprocedure)
  INTO v_definition;
  v_updated := replace(v_definition, v_anchor, v_replacement);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not add investor capital serialization lock';
  END IF;
  EXECUTE v_updated;
END $$;
