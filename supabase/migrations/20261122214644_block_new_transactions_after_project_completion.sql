DO $$
DECLARE v_definition text; v_updated text;
v_anchor text :=
'    IF p_transaction_type NOT IN (' || chr(10) ||
'        ''income'', ''expense'', ''transfer'', ''investment'', ''withdrawal''' || chr(10) ||
'    ) THEN' || chr(10) ||
'        RAISE EXCEPTION ''نوع الحركة غير مدعوم'';' || chr(10) ||
'    END IF;';
v_replacement text := v_anchor || chr(10) ||
'    IF p_project_id IS NOT NULL THEN' || chr(10) ||
'        SELECT status INTO v_project_status FROM public.projects WHERE id = p_project_id;' || chr(10) ||
'        IF NOT FOUND OR v_project_status <> ''active'' THEN' || chr(10) ||
'            RAISE EXCEPTION ''لا يمكن تسجيل حركة جديدة على مشروع غير نشط أو مكتمل'';' || chr(10) ||
'        END IF;' || chr(10) ||
'    END IF;';
BEGIN
 SELECT pg_get_functiondef('public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid)'::regprocedure) INTO v_definition;
 v_updated:=replace(v_definition,v_anchor,v_replacement);
 IF v_updated=v_definition THEN RAISE EXCEPTION 'Could not add completed project transaction guard'; END IF;
 EXECUTE v_updated;
END $$;