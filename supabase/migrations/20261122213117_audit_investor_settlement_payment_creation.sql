ALTER TABLE public.transaction_audit_log
  DROP CONSTRAINT transaction_audit_log_action_check;
ALTER TABLE public.transaction_audit_log
  ADD CONSTRAINT transaction_audit_log_action_check
  CHECK (action IN ('edited','cancelled','settlement_payment_created'));

DO $$
DECLARE
  v_definition text;
  v_updated text;
  v_anchor text := '  RETURN v_payment_id;';
  v_replacement text :=
    '  INSERT INTO public.transaction_audit_log (' || chr(10) ||
    '    transaction_id, action, old_data, new_data, reason, performed_by' || chr(10) ||
    '  ) VALUES (' || chr(10) ||
    '    v_transaction_id, ''settlement_payment_created'', ''{}''::jsonb,' || chr(10) ||
    '    jsonb_build_object(''payment_id'', v_payment_id, ''amount'', p_amount, ''account_id'', p_account_id, ''journal_entry_id'', v_entry_id),' || chr(10) ||
    '    ''صرف أرباح مستحقة للمستثمر من تسوية معتمدة'', auth.uid()' || chr(10) ||
    '  );' || chr(10) || chr(10) ||
    '  RETURN v_payment_id;';
BEGIN
  SELECT pg_get_functiondef('public.record_investor_settlement_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)'::regprocedure)
  INTO v_definition;
  v_updated := replace(v_definition, v_anchor, v_replacement);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not safely add settlement payout creation audit';
  END IF;
  EXECUTE v_updated;
END $$;
