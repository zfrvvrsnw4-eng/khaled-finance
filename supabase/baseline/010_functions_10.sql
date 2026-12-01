-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.prepare_project_settlement_v2(p_settlement_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_settlement record;
    v_project record;
    v_agreement record;

    v_revenue numeric := 0;
    v_expenses numeric := 0;
    v_net_result numeric := 0;

    v_agreement_count integer := 0;
    v_total_capital numeric := 0;
    v_profit_pct_sum numeric := 0;
    v_loss_pct_sum numeric := 0;

    v_profit_pct numeric;
    v_loss_pct numeric;

    v_opening_loss numeric;
    v_profit_base numeric;
    v_recovered numeric;
    v_baba_cut numeric;
    v_current_loss numeric;
    v_closing_loss numeric;
    v_net_profit numeric;

    v_baba_gross_profit numeric := 0;
    v_baba_opening_loss numeric := 0;
    v_baba_recovered numeric := 0;
    v_baba_current_loss numeric := 0;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مسموح بتجهيز التسوية';
    END IF;

    SELECT *
    INTO v_settlement
    FROM public.project_settlements
    WHERE id = p_settlement_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'التسوية غير موجودة';
    END IF;

    IF v_settlement.status <> 'draft' THEN
        RAISE EXCEPTION 'يمكن تجهيز المسودات فقط';
    END IF;

    IF NOT public.can_prepare_settlement(p_settlement_id) THEN
        RAISE EXCEPTION
        'لا يمكن إعادة تجهيز هذه التسوية لوجود حركات خسائر أو مدفوعات مرتبطة بها';
    END IF;

    SELECT *
    INTO v_project
    FROM public.projects
    WHERE id = v_settlement.project_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'المشروع غير موجود';
    END IF;

    IF v_settlement.period_start IS NULL
       OR v_settlement.period_end IS NULL
       OR v_settlement.period_end < v_settlement.period_start
    THEN
        RAISE EXCEPTION 'فترة التسوية غير صحيحة';
    END IF;
    IF EXISTS (
        SELECT 1 FROM public.project_settlements s
        WHERE s.project_id = v_settlement.project_id
          AND s.id <> p_settlement_id
          AND s.status IN ('draft','approved')
          AND s.period_start <= v_settlement.period_end
          AND s.period_end >= v_settlement.period_start
    ) THEN
        RAISE EXCEPTION 'فترة التسوية تتداخل مع تسوية أخرى مسودة أو معتمدة';
    END IF;


    SELECT
        COUNT(*),
        COALESCE(SUM(a.capital_amount), 0),
        COALESCE(SUM(a.investor_profit_allocation_pct), 0),
        COALESCE(SUM(a.investor_loss_allocation_pct), 0)
    INTO
        v_agreement_count,
        v_total_capital,
        v_profit_pct_sum,
        v_loss_pct_sum
    FROM public.agreements a
    WHERE a.project_id = v_settlement.project_id
      AND a.valid_from <= v_settlement.period_start
      AND (a.valid_to IS NULL OR a.valid_to >= v_settlement.period_end)
          AND (NOT a.is_terminated OR a.valid_to IS NOT NULL);

    IF v_agreement_count = 0 THEN
        RAISE EXCEPTION 'لا توجد اتفاقات سارية طوال فترة التسوية';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.agreements a
        WHERE a.project_id = v_settlement.project_id
          AND a.valid_from <= v_settlement.period_start
          AND (a.valid_to IS NULL OR a.valid_to >= v_settlement.period_end)
          AND (NOT a.is_terminated OR a.valid_to IS NOT NULL)
        GROUP BY a.person_id
        HAVING COUNT(*) > 1
    ) THEN
        RAISE EXCEPTION 'يوجد أكثر من اتفاق سارٍ لنفس المستثمر';
    END IF;

    IF v_project.profit_distribution_method = 'capital' THEN
        IF v_total_capital <= 0 THEN
            RAISE EXCEPTION 'إجمالي رأس المال يجب أن يكون أكبر من صفر';
        END IF;
    ELSIF v_profit_pct_sum <> 100 THEN
        RAISE EXCEPTION 'مجموع نسب توزيع الأرباح يجب أن يساوي 100%%';
    END IF;

    IF v_project.loss_distribution_method = 'capital' THEN
        IF v_total_capital <= 0 THEN
            RAISE EXCEPTION 'إجمالي رأس المال يجب أن يكون أكبر من صفر';
        END IF;
    ELSIF v_loss_pct_sum <> 100 THEN
        RAISE EXCEPTION 'مجموع نسب توزيع خسائر المستثمرين يجب أن يساوي 100%%';
    END IF;

    SELECT total_revenue, total_expenses, net_result
    INTO v_revenue, v_expenses, v_net_result
    FROM public.get_project_financial_result(
        v_settlement.project_id,
        v_settlement.period_start,
        v_settlement.period_end
    );

    UPDATE public.project_settlements
    SET
        total_project_profit = GREATEST(v_net_result, 0),
        total_project_loss = GREATEST(-v_net_result, 0)
    WHERE id = p_settlement_id;

    DELETE FROM public.settlement_allocations
    WHERE settlement_id = p_settlement_id;

    DELETE FROM public.settlement_agreement_snapshots
    WHERE settlement_id = p_settlement_id;

    FOR v_agreement IN
        SELECT a.*
        FROM public.agreements a
        WHERE a.project_id = v_settlement.project_id
          AND a.valid_from <= v_settlement.period_start
          AND (a.valid_to IS NULL OR a.valid_to >= v_settlement.period_end)
          AND (NOT a.is_terminated OR a.valid_to IS NOT NULL)
        ORDER BY a.person_id
    LOOP
        IF v_project.profit_distribution_method = 'capital' THEN
            v_profit_pct :=
                v_agreement.capital_amount / v_total_capital * 100;
        ELSE
            v_profit_pct := v_agreement.investor_profit_allocation_pct;
        END IF;

        IF v_project.loss_distribution_method = 'capital' THEN
            v_loss_pct :=
                v_agreement.capital_amount / v_total_capital * 100;
        ELSE
            v_loss_pct := v_agreement.investor_loss_allocation_pct;
        END IF;

        INSERT INTO public.settlement_agreement_snapshots (
            settlement_id,
            person_id,
            original_agreement_id,
            capital_amount,
            investor_profit_allocation_pct,
            investor_loss_allocation_pct,
            baba_profit_cut_pct
        )
        VALUES (
            p_settlement_id,
            v_agreement.person_id,
            v_agreement.id,
            v_agreement.capital_amount,
            v_profit_pct,
            v_loss_pct,
            v_agreement.baba_profit_cut_pct
        );

        v_opening_loss := public.get_party_opening_loss(
            v_settlement.project_id,
            'investor',
            v_agreement.person_id,
            v_settlement.period_start
        );

        v_profit_base :=
            GREATEST(v_net_result, 0) * v_profit_pct / 100;

        v_recovered := LEAST(v_profit_base, v_opening_loss);

        v_baba_cut :=
            (v_profit_base - v_recovered)
            * v_agreement.baba_profit_cut_pct / 100;

        v_net_profit :=
            v_profit_base - v_recovered - v_baba_cut;

        v_current_loss :=
            GREATEST(-v_net_result, 0)
            * (100 - v_project.baba_loss_share_pct)
            / 100
            * v_loss_pct / 100;

        v_closing_loss :=
            v_opening_loss - v_recovered + v_current_loss;

        INSERT INTO public.settlement_allocations (
            settlement_id,
            party_type,
            person_id,
            profit_base_share,
            baba_profit_cut,
            net_profit_entitlement,
            opening_loss_balance,
            current_loss_share,
            loss_recovered_from_profit,
            closing_loss_balance,
            net_payable
        )
        VALUES (
            p_settlement_id,
            'investor',
            v_agreement.person_id,
            v_profit_base,
            v_baba_cut,
            v_net_profit,
            v_opening_loss,
            v_current_loss,
            v_recovered,
            v_closing_loss,
            v_net_profit
        );

        v_baba_gross_profit :=
            v_baba_gross_profit + v_baba_cut;
    END LOOP;

    v_baba_opening_loss := public.get_party_opening_loss(
        v_settlement.project_id,
        'owner',
        NULL,
        v_settlement.period_start
    );

    v_baba_recovered :=
        LEAST(v_baba_gross_profit, v_baba_opening_loss);

    v_baba_current_loss :=
        GREATEST(-v_net_result, 0)
        * v_project.baba_loss_share_pct / 100;

    IF v_baba_gross_profit > 0
       OR v_baba_opening_loss > 0
       OR v_baba_current_loss > 0
    THEN
        INSERT INTO public.settlement_allocations (
            settlement_id,
            party_type,
            person_id,
            profit_base_share,
            baba_profit_cut,
            net_profit_entitlement,
            opening_loss_balance,
            current_loss_share,
            loss_recovered_from_profit,
            closing_loss_balance,
            net_payable
        )
        VALUES (
            p_settlement_id,
            'owner',
            NULL,
            v_baba_gross_profit,
            0,
            v_baba_gross_profit - v_baba_recovered,
            v_baba_opening_loss,
            v_baba_current_loss,
            v_baba_recovered,
            v_baba_opening_loss
                - v_baba_recovered
                + v_baba_current_loss,
            v_baba_gross_profit - v_baba_recovered
        );
    END IF;

END;
$function$
;
