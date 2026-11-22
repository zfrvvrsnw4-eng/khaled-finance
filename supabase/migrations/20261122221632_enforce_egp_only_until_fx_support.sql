DO $$
DECLARE v_definition text;v_updated text;
v_currency_anchor text :=
'    IF v_from.currency IS DISTINCT FROM v_to.currency THEN' || chr(10) ||
'        RAISE EXCEPTION ''لا يمكن تسجيل حركة بين حسابين بعملتين مختلفتين'';' || chr(10) ||
'    END IF;';
v_currency_replacement text := v_currency_anchor || chr(10) ||
'    IF v_from.currency <> ''EGP'' OR v_to.currency <> ''EGP'' THEN' || chr(10) ||
'        RAISE EXCEPTION ''النظام يدعم حاليًا تسجيل الحركات بالجنيه المصري فقط حتى إضافة معالجة فروق العملة'';' || chr(10) ||
'    END IF;';
v_account_anchor text :=
'    IF NULLIF(btrim(p_account_name), '''') IS NULL THEN' || chr(10) ||
'        RAISE EXCEPTION ''اسم الحساب مطلوب'';' || chr(10) ||
'    END IF;';
v_account_replacement text := v_account_anchor || chr(10) ||
'    IF COALESCE(NULLIF(p_currency, ''''), ''EGP'') <> ''EGP'' THEN' || chr(10) ||
'        RAISE EXCEPTION ''إنشاء الحسابات متاح حاليًا بالجنيه المصري فقط حتى إضافة معالجة فروق العملة'';' || chr(10) ||
'    END IF;';
BEGIN
 SELECT pg_get_functiondef('public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid)'::regprocedure) INTO v_definition;
 v_updated:=replace(v_definition,v_currency_anchor,v_currency_replacement);
 IF v_updated=v_definition THEN RAISE EXCEPTION 'Transaction currency anchor missing'; END IF;
 EXECUTE v_updated;
 SELECT pg_get_functiondef('public.create_account_with_opening_balance(text,text,uuid,uuid,text,numeric,text)'::regprocedure) INTO v_definition;
 v_updated:=replace(v_definition,v_account_anchor,v_account_replacement);
 IF v_updated=v_definition THEN RAISE EXCEPTION 'Account currency anchor missing'; END IF;
 EXECUTE v_updated;
END $$;