DO $$
DECLARE
  v_definition text;
  v_updated text;
  v_expense_anchor text :=
    '            RAISE EXCEPTION ''حسابات المصروف غير صحيحة'';' || chr(10) ||
    '        END IF;';
  v_expense_replacement text := v_expense_anchor || chr(10) ||
    '        IF v_from.currency <> v_to.currency OR v_from.normal_balance <> ''debit'' THEN' || chr(10) ||
    '            RAISE EXCEPTION ''عملة أو طبيعة حساب الدفع غير صحيحة'';' || chr(10) ||
    '        END IF;' || chr(10) ||
    '        SELECT v_from.opening_balance + COALESCE(SUM(jl.debit - jl.credit), 0)' || chr(10) ||
    '        INTO v_available_balance FROM public.journal_lines jl' || chr(10) ||
    '        JOIN public.journal_entries je ON je.id = jl.journal_entry_id' || chr(10) ||
    '        WHERE jl.account_id = v_from.id AND je.status = ''posted'';' || chr(10) ||
    '        IF v_available_balance < p_amount THEN' || chr(10) ||
    '            RAISE EXCEPTION ''رصيد حساب الدفع غير كافٍ. المتاح: %، المطلوب: %'', v_available_balance, p_amount;' || chr(10) ||
    '        END IF;';
  v_transfer_anchor text :=
    '            RAISE EXCEPTION ''التحويل متاح بين الخزينة والبنك فقط'';' || chr(10) ||
    '        END IF;';
  v_transfer_replacement text := v_transfer_anchor || chr(10) ||
    '        IF v_from.currency <> v_to.currency OR v_from.normal_balance <> ''debit'' OR v_to.normal_balance <> ''debit'' THEN' || chr(10) ||
    '            RAISE EXCEPTION ''عملة أو طبيعة حسابات التحويل غير صحيحة'';' || chr(10) ||
    '        END IF;' || chr(10) ||
    '        IF v_from.project_id IS NOT NULL AND v_to.project_id IS NOT NULL AND v_from.project_id <> v_to.project_id THEN' || chr(10) ||
    '            RAISE EXCEPTION ''لا يمكن التحويل مباشرة بين حسابات مشروعين مختلفين'';' || chr(10) ||
    '        END IF;' || chr(10) ||
    '        SELECT v_from.opening_balance + COALESCE(SUM(jl.debit - jl.credit), 0)' || chr(10) ||
    '        INTO v_available_balance FROM public.journal_lines jl' || chr(10) ||
    '        JOIN public.journal_entries je ON je.id = jl.journal_entry_id' || chr(10) ||
    '        WHERE jl.account_id = v_from.id AND je.status = ''posted'';' || chr(10) ||
    '        IF v_available_balance < p_amount THEN' || chr(10) ||
    '            RAISE EXCEPTION ''رصيد حساب المصدر غير كافٍ للتحويل. المتاح: %، المطلوب: %'', v_available_balance, p_amount;' || chr(10) ||
    '        END IF;';
BEGIN
  SELECT pg_get_functiondef('public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid)'::regprocedure)
  INTO v_definition;
  v_updated := replace(v_definition, v_expense_anchor, v_expense_replacement);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not add cash balance validation for expenses';
  END IF;
  v_definition := v_updated;
  v_updated := replace(v_definition, v_transfer_anchor, v_transfer_replacement);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not add cash balance validation for transfers';
  END IF;
  EXECUTE v_updated;
END $$;
