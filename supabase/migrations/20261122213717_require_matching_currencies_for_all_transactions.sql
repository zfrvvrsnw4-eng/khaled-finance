DO $$
DECLARE
  v_definition text;
  v_updated text;
  v_anchor text :=
    '    IF NOT FOUND THEN' || chr(10) ||
    '        RAISE EXCEPTION ''حساب الوجهة غير موجود أو غير نشط'';' || chr(10) ||
    '    END IF;';
  v_replacement text := v_anchor || chr(10) || chr(10) ||
    '    IF v_from.currency IS DISTINCT FROM v_to.currency THEN' || chr(10) ||
    '        RAISE EXCEPTION ''لا يمكن تسجيل حركة بين حسابين بعملتين مختلفتين'';' || chr(10) ||
    '    END IF;';
BEGIN
  SELECT pg_get_functiondef('public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid)'::regprocedure)
  INTO v_definition;
  v_updated := replace(v_definition, v_anchor, v_replacement);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not safely add account currency validation';
  END IF;
  EXECUTE v_updated;
END $$;
