DO $$
DECLARE
  v_definition text;
  v_updated text;
  v_anchor text :=
    '    ELSIF p_transaction_type = ''transfer'' THEN' || chr(10) ||
    '        IF v_from.account_type NOT IN (''cash'', ''bank'')' || chr(10) ||
    '           OR v_to.account_type NOT IN (''cash'', ''bank'')' || chr(10) ||
    '        THEN' || chr(10) ||
    '            RAISE EXCEPTION ''التحويل متاح بين الخزينة والبنك فقط'';' || chr(10) ||
    '        END IF;' || chr(10) ||
    '        IF v_from.normal_balance <> ''debit'' OR v_to.normal_balance <> ''debit'' THEN' || chr(10) ||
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
  v_replacement text :=
    '    ELSIF p_transaction_type = ''transfer'' THEN' || chr(10) ||
    '        IF v_from.account_type NOT IN (''cash'', ''bank'', ''project_funds'')' || chr(10) ||
    '           OR v_to.account_type NOT IN (''cash'', ''bank'', ''project_funds'')' || chr(10) ||
    '           OR (v_from.account_type = ''project_funds'' AND v_to.account_type = ''project_funds'')' || chr(10) ||
    '        THEN' || chr(10) ||
    '            RAISE EXCEPTION ''التحويل متاح بين الخزينة والبنك وأموال المشروع'';' || chr(10) ||
    '        END IF;' || chr(10) ||
    '        IF (v_from.account_type = ''project_funds'' AND v_from.project_id IS NULL)' || chr(10) ||
    '           OR (v_to.account_type = ''project_funds'' AND v_to.project_id IS NULL) THEN' || chr(10) ||
    '            RAISE EXCEPTION ''حساب أموال المشروع يجب أن يكون مرتبطًا بمشروع'';' || chr(10) ||
    '        END IF;' || chr(10) ||
    '        IF v_from.project_id IS NOT NULL AND v_to.project_id IS NOT NULL AND v_from.project_id <> v_to.project_id THEN' || chr(10) ||
    '            RAISE EXCEPTION ''لا يمكن التحويل مباشرة بين حسابات مشروعين مختلفين'';' || chr(10) ||
    '        END IF;' || chr(10) ||
    '        IF p_project_id IS DISTINCT FROM COALESCE(v_from.project_id, v_to.project_id) THEN' || chr(10) ||
    '            RAISE EXCEPTION ''المشروع المحدد لا يطابق نطاق حسابات التحويل'';' || chr(10) ||
    '        END IF;' || chr(10) ||
    '        IF v_from.normal_balance <> ''debit'' OR v_to.normal_balance <> ''debit'' THEN' || chr(10) ||
    '            RAISE EXCEPTION ''طبيعة حسابات التحويل غير صحيحة'';' || chr(10) ||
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
  v_updated := replace(v_definition, v_anchor, v_replacement);
  IF v_updated = v_definition THEN
    RAISE EXCEPTION 'Could not safely replace project transfer validation block';
  END IF;
  EXECUTE v_updated;
END $$;
