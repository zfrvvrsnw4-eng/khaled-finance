DO $$
DECLARE
  v_def text;
  v_new text;
BEGIN
  v_def := pg_get_functiondef('public.prepare_project_settlement_v2(uuid)'::regprocedure);
  IF position('IF auth.uid() IS NULL THEN' in v_def) > 0 THEN
    RETURN;
  END IF;

  v_new := regexp_replace(
    v_def,
    'IF auth\.uid\(\) IS NOT NULL[[:space:]]+AND public\.current_user_role\(\) NOT IN \(''owner'', ''operator''\)[[:space:]]+THEN[[:space:]]+RAISE EXCEPTION ''غير مسموح بتجهيز التسوية'';[[:space:]]+END IF;',
    'IF auth.uid() IS NULL THEN
        RAISE EXCEPTION ''يجب تسجيل الدخول أولاً'';
    END IF;

    IF COALESCE(public.current_user_role(), '''') NOT IN (''owner'', ''operator'') THEN
        RAISE EXCEPTION ''غير مسموح بتجهيز التسوية'';
    END IF;',
    's'
  );

  IF v_new = v_def THEN
    RAISE EXCEPTION 'Could not locate the original settlement authorization guard';
  END IF;

  EXECUTE v_new;
END $$;
