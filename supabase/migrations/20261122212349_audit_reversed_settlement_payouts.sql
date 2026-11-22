DO $$
DECLARE
  v_definition text;
  v_updated text;
  v_anchor text := '  WHERE id = p_payment_id;' || chr(10) || chr(10) || '  RETURN v_reversal_entry_id;';
  v_replacement text := '  WHERE id = p_payment_id;' || chr(10) || chr(10) ||
    '  INSERT INTO public.transaction_audit_log (' || chr(10) ||
    '    transaction_id, action, old_data, new_data, reason, performed_by' || chr(10) ||
    '  ) VALUES (' || chr(10) ||
    '    v_transaction.id, ''cancelled'', to_jsonb(v_transaction),' || chr(10) ||
    '    jsonb_build_object(''status'', ''cancelled'', ''reversal_journal_entry_id'', v_reversal_entry_id, ''settlement_payment_id'', p_payment_id),' || chr(10) ||
    '    btrim(p_reason), auth.uid()' || chr(10) ||
    '  );' || chr(10) || chr(10) ||
    '  RETURN v_reversal_entry_id;';
BEGIN
  SELECT pg_get_functiondef('public.reverse_investor_settlement_payment(uuid,text)'::regprocedure)
  INTO v_definition;
  v_updated := replace(v_definition, v_anchor, v_replacement);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not safely add audit log to reverse_investor_settlement_payment';
  END IF;
  EXECUTE v_updated;
END $$;
