-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.create_account_with_opening_balance(p_account_name text, p_account_type text, p_project_id uuid, p_owner_person_id uuid, p_currency text, p_opening_amount numeric, p_account_category text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_role text;
    v_account_id uuid;
    v_equity_account_id uuid;
    v_entry_id uuid;
    v_normal_balance text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    v_role := COALESCE(public.current_user_role(), '');
    IF v_role NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مسموح بإنشاء الحسابات';
    END IF;

    IF NULLIF(btrim(p_account_name), '') IS NULL THEN
        RAISE EXCEPTION 'اسم الحساب مطلوب';
    END IF;
    IF COALESCE(NULLIF(p_currency, ''), 'EGP') <> 'EGP' THEN
        RAISE EXCEPTION 'إنشاء الحسابات متاح حاليًا بالجنيه المصري فقط حتى إضافة معالجة فروق العملة';
    END IF;

    IF p_opening_amount IS NULL OR p_opening_amount < 0 THEN
        RAISE EXCEPTION 'الرصيد الافتتاحي يجب ألا يكون سالبًا';
    END IF;

    IF p_account_type = 'investor_funds' AND p_owner_person_id IS NULL THEN
        RAISE EXCEPTION 'يجب ربط حساب أموال المستثمر بشخص';
    END IF;

    IF p_account_type IN ('project_funds', 'revenue', 'expense') AND p_project_id IS NULL THEN
        RAISE EXCEPTION 'يجب ربط حساب أموال المشروع أو الإيرادات أو المصروفات بمشروع';
    END IF;

    IF p_opening_amount > 0
       AND p_account_type NOT IN ('cash', 'bank', 'asset', 'liability', 'personal') THEN
        RAISE EXCEPTION 'الرصيد الافتتاحي مسموح فقط لحسابات النقدية والبنوك والأصول والالتزامات والحسابات الشخصية';
    END IF;

    IF p_opening_amount > 0 AND v_role <> 'owner' THEN
        RAISE EXCEPTION 'إدخال رصيد افتتاحي يحتاج اعتماد المالك';
    END IF;

    INSERT INTO public.accounts (
        account_name, account_type, project_id, owner_person_id,
        currency, opening_balance, is_active, account_category
    )
    VALUES (
        btrim(p_account_name), p_account_type, p_project_id, p_owner_person_id,
        COALESCE(NULLIF(p_currency, ''), 'EGP'), 0, true, NULLIF(btrim(p_account_category), '')
    )
    RETURNING id INTO v_account_id;

    IF p_opening_amount > 0 THEN
        SELECT normal_balance
        INTO v_normal_balance
        FROM public.accounts
        WHERE id = v_account_id;

        PERFORM pg_advisory_xact_lock(hashtextextended('khaled-finance-opening-equity', 0));

        SELECT id
        INTO v_equity_account_id
        FROM public.accounts
        WHERE account_name = 'حقوق الملكية - الأرصدة الافتتاحية'
          AND account_type = 'equity'
          AND project_id IS NULL
          AND owner_person_id IS NULL
          AND is_active = true
        ORDER BY created_at
        LIMIT 1
        FOR UPDATE;

        IF v_equity_account_id IS NULL THEN
            INSERT INTO public.accounts (
                account_name, account_type, currency, opening_balance,
                is_active, account_category
            )
            VALUES (
                'حقوق الملكية - الأرصدة الافتتاحية', 'equity',
                COALESCE(NULLIF(p_currency, ''), 'EGP'), 0,
                true, 'opening_balance_equity'
            )
            RETURNING id INTO v_equity_account_id;
        END IF;

        INSERT INTO public.journal_entries(entry_date, description, status)
        VALUES (now(), 'قيد افتتاحي للحساب: ' || btrim(p_account_name), 'draft')
        RETURNING id INTO v_entry_id;

        IF v_normal_balance = 'debit' THEN
            INSERT INTO public.journal_lines(journal_entry_id, account_id, debit, credit, description)
            VALUES
              (v_entry_id, v_account_id, p_opening_amount, 0, 'الرصيد الافتتاحي للحساب'),
              (v_entry_id, v_equity_account_id, 0, p_opening_amount, 'مقابل الرصيد الافتتاحي');
        ELSE
            INSERT INTO public.journal_lines(journal_entry_id, account_id, debit, credit, description)
            VALUES
              (v_entry_id, v_equity_account_id, p_opening_amount, 0, 'مقابل الرصيد الافتتاحي'),
              (v_entry_id, v_account_id, 0, p_opening_amount, 'الرصيد الافتتاحي للحساب');
        END IF;

        PERFORM public.post_journal_entry(v_entry_id);
    END IF;

    RETURN v_account_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.create_unit_installment_schedule(p_sale_id uuid, p_installment_count integer, p_first_due_date date)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  v_sale public.unit_sales%rowtype;
  v_paid numeric(18,2);
  v_remaining numeric(18,2);
  v_base_cents bigint;
  v_total_cents bigint;
  v_amount numeric(18,2);
  v_inst_id uuid;
  v_receipt record;
  v_inst record;
  v_receipt_left numeric(18,2);
  v_inst_left numeric(18,2);
  v_alloc numeric(18,2);
  v_count integer := 0;
  i integer;
  v_due date;
begin
  if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then
    raise exception 'غير مصرح بإنشاء جدول أقساط';
  end if;
  if p_sale_id is null or p_first_due_date is null or p_installment_count is null
     or p_installment_count < 1 or p_installment_count > 120 then
    raise exception 'بيانات جدول الأقساط غير صحيحة';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('unit-installment-schedule:'||p_sale_id::text,0));
  select * into v_sale from public.unit_sales where id=p_sale_id and status='active' for update;
  if not found then raise exception 'عقد البيع غير موجود أو غير نشط'; end if;

  if exists(select 1 from public.unit_installments where sale_id=p_sale_id) then
    raise exception 'يوجد جدول أقساط لهذا العقد بالفعل';
  end if;

  select coalesce(sum(amount),0) into v_paid
  from public.unit_sale_receipts where sale_id=p_sale_id and status='completed';

  v_remaining := round(v_sale.sale_price-v_paid,2);
  if v_remaining <= 0 then raise exception 'لا يوجد رصيد متبقٍ لإنشاء أقساط'; end if;

  v_total_cents := round(v_remaining*100)::bigint;
  v_base_cents := v_total_cents / p_installment_count;

  for i in 1..p_installment_count loop
    v_due := (p_first_due_date + (i-1)*interval '1 month')::date;
    v_amount := case when i=p_installment_count
      then (v_total_cents-v_base_cents*(p_installment_count-1))/100.0
      else v_base_cents/100.0 end;
    insert into public.unit_installments(sale_id,installment_no,due_date,amount,description)
    values(p_sale_id,i,v_due,v_amount,'قسط '||i||' من عقد '||left(p_sale_id::text,8))
    returning id into v_inst_id;
    v_count := v_count+1;
  end loop;

  -- Allocate receipts collected before the installment plan existed, oldest first.
  for v_receipt in
    select id,amount from public.unit_sale_receipts
    where sale_id=p_sale_id and status='completed'
    order by receipt_date,id
  loop
    v_receipt_left := v_receipt.amount;
    for v_inst in
      select i.id,i.amount-coalesce((select sum(a.amount) from public.unit_installment_allocations a where a.installment_id=i.id),0) as balance
      from public.unit_installments i
      where i.sale_id=p_sale_id
      order by i.due_date,i.installment_no
    loop
      exit when v_receipt_left <= 0;
      v_inst_left := greatest(v_inst.balance,0);
      if v_inst_left > 0 then
        v_alloc := least(v_receipt_left,v_inst_left);
        insert into public.unit_installment_allocations(installment_id,receipt_id,amount)
        values(v_inst.id,v_receipt.id,v_alloc);
        v_receipt_left := v_receipt_left-v_alloc;
      end if;
    end loop;
    if v_receipt_left > 0 then
      raise exception 'تعذر توزيع كامل إيصال التحصيل على الأقساط';
    end if;
  end loop;

  return v_count;
end;
$function$
;
