-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.reverse_transaction_journal(p_transaction_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_transaction public.transactions%ROWTYPE;
    v_entry_id uuid;
    v_reversal_entry_id uuid;
    v_entry_count integer;
    v_line_count integer;
    v_total_debit numeric;
    v_total_credit numeric;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '')
       NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مصرح لك';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) < 3 THEN
        RAISE EXCEPTION 'يجب إدخال سبب واضح';
    END IF;

    SELECT *
    INTO v_transaction
    FROM public.transactions
    WHERE id = p_transaction_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'الحركة غير موجودة';
    END IF;

    IF v_transaction.status <> 'active'
       OR v_transaction.reversal_journal_entry_id IS NOT NULL THEN
        RAISE EXCEPTION 'الحركة غير نشطة أو تم عكسها مسبقاً';
    END IF;

    SELECT COUNT(*), (array_agg(id))[1]
    INTO v_entry_count, v_entry_id
    FROM public.journal_entries
    WHERE transaction_id = p_transaction_id;

    IF v_entry_count <> 1 THEN
        RAISE EXCEPTION 'يجب أن يكون للحركة قيد يومية واحد فقط';
    END IF;

    PERFORM 1
    FROM public.journal_entries
    WHERE id = v_entry_id
      AND status = 'posted'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'القيد الأصلي غير مرحّل';
    END IF;

    SELECT
        COUNT(*),
        COALESCE(SUM(debit), 0),
        COALESCE(SUM(credit), 0)
    INTO
        v_line_count,
        v_total_debit,
        v_total_credit
    FROM public.journal_lines
    WHERE journal_entry_id = v_entry_id;

    IF v_line_count = 0 THEN
        RAISE EXCEPTION 'القيد الأصلي لا يحتوي على سطور';
    END IF;

    IF v_total_debit <= 0
       OR v_total_credit <= 0
       OR v_total_debit <> v_total_credit THEN
        RAISE EXCEPTION
            'القيد الأصلي غير متوازن. المدين: %، الدائن: %',
            v_total_debit, v_total_credit;
    END IF;

    INSERT INTO public.journal_entries (
        entry_date,
        description,
        status,
        transaction_id
    )
    VALUES (
        now(),
        'عكس الحركة: ' || trim(p_reason),
        'draft',
        NULL
    )
    RETURNING id INTO v_reversal_entry_id;

    INSERT INTO public.journal_lines (
        journal_entry_id,
        account_id,
        debit,
        credit,
        description
    )
    SELECT
        v_reversal_entry_id,
        account_id,
        credit,
        debit,
        'عكس: ' || COALESCE(description, '')
    FROM public.journal_lines
    WHERE journal_entry_id = v_entry_id;

    UPDATE public.journal_entries
    SET status = 'posted'
    WHERE id = v_reversal_entry_id
      AND status = 'draft';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'فشل ترحيل القيد العكسي';
    END IF;

    UPDATE public.transactions
    SET reversal_journal_entry_id = v_reversal_entry_id
    WHERE id = p_transaction_id;

    RETURN v_reversal_entry_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  cmd record;
  tbl name;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        SELECT c.relname INTO tbl FROM pg_catalog.pg_class c WHERE c.oid = cmd.objid;
        EXECUTE format('alter table if exists %I.%I enable row level security', cmd.schema_name, tbl);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.set_account_normal_balance()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    NEW.normal_balance :=
        CASE
            WHEN NEW.account_type IN (
                'asset', 'cash', 'bank',
                'project_funds', 'personal'
            ) THEN 'debit'
            WHEN NEW.account_type IN (
                'liability', 'equity',
                'investor_funds', 'revenue'
            ) THEN 'credit'
            WHEN NEW.account_type = 'expense' THEN 'debit'
        END;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.sync_project_unit_sale_status()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
begin
 if tg_op='INSERT' and new.status='active' then
  update public.project_units set status='sold',updated_at=now() where id=new.unit_id;
 elsif tg_op='UPDATE' and old.status is distinct from new.status then
  if new.status='active' then
   update public.project_units set status='sold',updated_at=now() where id=new.unit_id;
  elsif new.status='cancelled' then
   update public.project_units set status='available',updated_at=now() where id=new.unit_id and status='sold';
  end if;
 end if;
 return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.sync_unit_reservation_status()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare v_unit_id uuid;
begin
 if tg_op='UPDATE' and old.unit_id is distinct from new.unit_id then
  raise exception 'لا يمكن نقل الحجز إلى وحدة أخرى؛ ألغِ الحجز وأنشئ حجزًا جديدًا';
 end if;
 v_unit_id := new.unit_id;
 if exists(select 1 from public.unit_sales s where s.unit_id=v_unit_id and s.status='active') then
  update public.project_units set status='sold',updated_at=now() where id=v_unit_id;
 elsif exists(select 1 from public.unit_reservations r where r.unit_id=v_unit_id and r.status='active') then
  update public.project_units set status='reserved',updated_at=now() where id=v_unit_id;
 else
  update public.project_units set status='available',updated_at=now() where id=v_unit_id and status<>'delivered';
 end if;
 return null;
end;
$function$
;
