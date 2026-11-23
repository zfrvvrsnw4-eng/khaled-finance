-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.get_project_financial_result(p_project_id uuid, p_period_start date, p_period_end date)
 RETURNS TABLE(total_revenue numeric, total_expenses numeric, net_result numeric)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF p_project_id IS NULL
       OR p_period_start IS NULL
       OR p_period_end IS NULL THEN
        RAISE EXCEPTION 'Project and period are required';
    END IF;

    IF p_period_end < p_period_start THEN
        RAISE EXCEPTION 'Invalid settlement period';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.projects
        WHERE id = p_project_id
    ) THEN
        RAISE EXCEPTION 'Project does not exist';
    END IF;

    RETURN QUERY
    SELECT
        COALESCE(SUM(
            CASE WHEN a.account_type = 'revenue'
                THEN jl.credit - jl.debit ELSE 0 END
        ), 0),
        COALESCE(SUM(
            CASE WHEN a.account_type = 'expense'
                THEN jl.debit - jl.credit ELSE 0 END
        ), 0),
        COALESCE(SUM(
            CASE
                WHEN a.account_type = 'revenue'
                    THEN jl.credit - jl.debit
                WHEN a.account_type = 'expense'
                    THEN jl.credit - jl.debit
                ELSE 0
            END
        ), 0)
    FROM public.journal_lines jl
    JOIN public.journal_entries je
        ON je.id = jl.journal_entry_id
    JOIN public.accounts a
        ON a.id = jl.account_id
    WHERE a.project_id = p_project_id
      AND a.account_type IN ('revenue', 'expense')
      AND je.status = 'posted'
      AND je.entry_date >= p_period_start
      AND je.entry_date < (p_period_end + 1);
END;
$function$
;

CREATE OR REPLACE FUNCTION public.guard_unit_sale_lifecycle()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
begin
  if coalesce(public.current_user_role(),'') not in ('owner','operator') then
    raise exception 'غير مصرح بتغيير حالة عقد البيع';
  end if;

  if tg_op = 'DELETE' then
    raise exception 'حذف عقود البيع ممنوع للحفاظ على السجل التاريخي. استخدم الإلغاء المنضبط بعد تسوية الحركات';
  end if;

  if old.status is distinct from new.status then
    if old.status <> 'active' or new.status <> 'cancelled' then
      raise exception 'تغيير حالة عقد البيع غير مسموح بهذا المسار';
    end if;

    if exists (
      select 1 from public.unit_sale_receipts r
      where r.sale_id = old.id and r.status = 'completed'
    ) then
      raise exception 'لا يمكن إلغاء عقد عليه تحصيلات فعالة. يجب تنفيذ مسار رد/عكس التحصيلات أولًا';
    end if;

    if exists (
      select 1 from public.unit_installments i where i.sale_id = old.id
    ) then
      raise exception 'لا يمكن إلغاء عقد له جدول أقساط. يجب تسوية جدول الأقساط أولًا';
    end if;

    if exists (
      select 1 from public.unit_reservation_deposit_applications a
      where a.sale_id = old.id
    ) then
      raise exception 'لا يمكن إلغاء عقد حُوّل إليه عربون حجز قبل تنفيذ تسوية عكسية معتمدة';
    end if;

    if exists (
      select 1 from public.unit_reservations r
      where r.unit_id = old.unit_id and r.status = 'converted'
    ) then
      raise exception 'لا يمكن إلغاء العقد المرتبط بحجز محوّل قبل إعادة تسوية حالة الحجز';
    end if;
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.post_journal_entry(p_entry_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_status text;
    v_debit numeric(18,2);
    v_credit numeric(18,2);
    v_line_count integer;
    v_role text;
BEGIN
    -- Only the owner can post entries through the application
    IF auth.uid() IS NOT NULL THEN
        SELECT role INTO v_role
        FROM public.user_profiles
        WHERE user_id = auth.uid();

        IF v_role IS DISTINCT FROM 'owner' THEN
            RAISE EXCEPTION 'Only the owner can post journal entries';
        END IF;
    END IF;

    -- Lock the entry to prevent simultaneous posting
    SELECT status INTO v_status
    FROM public.journal_entries
    WHERE id = p_entry_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Journal entry not found';
    END IF;

    IF v_status <> 'draft' THEN
        RAISE EXCEPTION 'Only draft entries can be posted';
    END IF;

    -- Calculate debit and credit totals
    SELECT
        COALESCE(SUM(debit), 0),
        COALESCE(SUM(credit), 0),
        COUNT(*)
    INTO v_debit, v_credit, v_line_count
    FROM public.journal_lines
    WHERE journal_entry_id = p_entry_id;

    IF v_line_count < 2 THEN
        RAISE EXCEPTION 'At least two journal lines are required';
    END IF;

    IF v_debit <= 0 OR v_credit <= 0 THEN
        RAISE EXCEPTION 'Debit and credit must both be greater than zero';
    END IF;

    IF v_debit <> v_credit THEN
        RAISE EXCEPTION
            'Journal entry is unbalanced. Debit: %, Credit: %',
            v_debit, v_credit;
    END IF;

    UPDATE public.journal_entries
    SET status = 'posted'
    WHERE id = p_entry_id;

    RETURN 'Journal entry posted successfully';
END;
$function$
;
