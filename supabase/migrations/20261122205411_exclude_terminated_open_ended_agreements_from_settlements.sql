DO $$
DECLARE
  v_def text;
  v_new text;
  v_old text := 'AND (a.valid_to IS NULL OR a.valid_to >= v_settlement.period_end)';
  v_added text := 'AND (a.valid_to IS NULL OR a.valid_to >= v_settlement.period_end)
          AND (NOT a.is_terminated OR a.valid_to IS NOT NULL)';
BEGIN
  v_def := pg_get_functiondef('public.prepare_project_settlement_v2(uuid)'::regprocedure);
  IF position('AND (NOT a.is_terminated OR a.valid_to IS NOT NULL)' in v_def) > 0 THEN
    RETURN;
  END IF;
  IF position(v_old in v_def) = 0 THEN
    RAISE EXCEPTION 'Could not locate agreement validity filter';
  END IF;
  v_new := replace(v_def, v_old, v_added);
  EXECUTE v_new;
END $$;
