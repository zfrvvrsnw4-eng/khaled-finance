DO $$
DECLARE
  v_definition text;
  v_updated text;
  v_anchor text := '    v_replacement_id :=';
  v_replacement text := '    IF EXISTS (SELECT 1 FROM public.settlement_payments sp WHERE sp.transaction_id = p_transaction_id) THEN' || chr(10) ||
    '        RAISE EXCEPTION ''لا يمكن تعديل حركة صرف مرتبطة بتسوية؛ استخدم إجراء عكس الصرف المخصص'';' || chr(10) ||
    '    END IF;' || chr(10) || chr(10) ||
    '    v_replacement_id :=';
BEGIN
  SELECT pg_get_functiondef('public.edit_transaction(uuid,text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,text,uuid)'::regprocedure)
  INTO v_definition;
  v_updated := replace(v_definition, v_anchor, v_replacement);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not safely add settlement-payment edit guard';
  END IF;
  EXECUTE v_updated;
END $$;

REVOKE ALL ON FUNCTION public.reverse_transaction_journal(uuid,text) FROM PUBLIC, anon, authenticated;
