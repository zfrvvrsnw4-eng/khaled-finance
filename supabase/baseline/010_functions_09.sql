-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.prepare_project_settlement(p_settlement_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_settlement public.project_settlements%ROWTYPE;
    v_fin record;
    v_agreement record;

    v_baba_loss_pct numeric;
    v_profit_pct numeric;
    v_loss_pct numeric;
    v_investor_count integer;
    v_duplicate_count integer;

    v_opening_loss numeric;
    v_profit_base numeric;
    v_recovered numeric;
    v_baba_cut numeric;
    v_net_profit numeric;
    v_current_loss numeric;
    v_closing_loss numeric;

    v_baba_gross_profit numeric := 0;
    v_baba_opening_loss numeric := 0;
    v_baba_recovered numeric := 0;
    v_baba_current_loss numeric := 0;
BEGIN
    SELECT *
    INTO v_settlement
    FROM public.project_settlements
    WHERE id = p_settlement_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Settlement not found';
    END IF;

    IF v_settlement.status <> 'draft' THEN
        RAISE EXCEPTION 'Only draft settlements can be prepared';
    END IF;

    SELECT COALESCE(baba_loss_share_pct, 0)
    INTO v_baba_loss_pct
    FROM public.projects
    WHERE id = v_settlement.project_id;

    IF v_baba_loss_pct < 0 OR v_baba_loss_pct > 100 THEN
        RAISE EXCEPTION 'Invalid Baba loss percentage';
    END IF;

    SELECT *
    INTO v_fin
    FROM public.get_project_financial_result(
        v_settlement.project_id,
        v_settlement.period_start,
        v_settlement.period_end
    );

    UPDATE public.project_settlements
    SET
        total_project_profit = GREATEST(v_fin.net_result, 0),
        total_project_loss = GREATEST(-v_fin.net_result, 0)
    WHERE id = p_settlement_id;

    SELECT
        COUNT(*),
        COALESCE(SUM(investor_profit_allocation_pct), 0),
        COALESCE(SUM(investor_loss_allocation_pct), 0)
    INTO
        v_investor_count,
        v_profit_pct,
        v_loss_pct
    FROM public.agreements
    WHERE project_id = v_settlement.project_id
      AND valid_from <= v_settlement.period_start
      AND (valid_to IS NULL OR valid_to >= v_settlement.period_end);

    SELECT COUNT(*)
    INTO v_duplicate_count
    FROM (
        SELECT person_id
        FROM public.agreements
        WHERE project_id = v_settlement.project_id
          AND valid_from <= v_settlement.period_start
          AND (valid_to IS NULL OR valid_to >= v_settlement.period_end)
        GROUP BY person_id
        HAVING COUNT(*) > 1
    ) duplicates;

    IF v_duplicate_count > 0 THEN
        RAISE EXCEPTION 'Multiple active agreements found for an investor';
    END IF;

    IF v_investor_count = 0
       AND (v_fin.net_result <> 0) THEN
        RAISE EXCEPTION 'No active investor agreements found';
    END IF;

    IF v_fin.net_result > 0
       AND ABS(v_profit_pct - 100) > 0.0001 THEN
        RAISE EXCEPTION 'Investor profit allocation must total 100 percent';
    END IF;

    IF v_fin.net_result < 0
       AND ABS(v_loss_pct - 100) > 0.0001 THEN
        RAISE EXCEPTION 'Investor loss allocation must total 100 percent';
    END IF;

    DELETE FROM public.settlement_allocations
    WHERE settlement_id = p_settlement_id;

    DELETE FROM public.settlement_agreement_snapshots
    WHERE settlement_id = p_settlement_id;

    FOR v_agreement IN
        SELECT *
        FROM public.agreements
        WHERE project_id = v_settlement.project_id
          AND valid_from <= v_settlement.period_start
          AND (valid_to IS NULL OR valid_to >= v_settlement.period_end)
        ORDER BY person_id
    LOOP

        INSERT INTO public.settlement_agreement_snapshots (
            settlement_id,
            person_id,
            original_agreement_id,
            capital_amount,
            investor_profit_allocation_pct,
            investor_loss_allocation_pct,
            baba_profit_cut_pct,
            captured_at
        )
        VALUES (
            p_settlement_id,
            v_agreement.person_id,
            v_agreement.id,
            v_agreement.capital_amount,
            v_agreement.investor_profit_allocation_pct,
            v_agreement.investor_loss_allocation_pct,
            v_agreement.baba_profit_cut_pct,
            now()
        );

        SELECT GREATEST(
            COALESCE((
                SELECT SUM(l.amount)
                FROM public.party_loss_ledger l
                JOIN public.project_settlements old_s
                    ON old_s.id = l.settlement_id
                WHERE l.project_id = v_settlement.project_id
                  AND l.party_type = 'investor'
                  AND l.person_id = v_agreement.person_id
                  AND l.entry_type = 'loss_created'
                  AND old_s.period_end < v_settlement.period_start
            ), 0)
            -
            COALESCE((
                SELECT SUM(link.amount)
                FROM public.party_loss_recovery_links link
                JOIN public.party_loss_ledger original
                    ON original.id = link.original_loss_entry_id
                JOIN public.project_settlements old_s
                    ON old_s.id = original.settlement_id
                WHERE original.project_id = v_settlement.project_id
                  AND original.party_type = 'investor'
                  AND original.person_id = v_agreement.person_id
                  AND old_s.period_end < v_settlement.period_start
            ), 0),
            0
        )
        INTO v_opening_loss;

        v_profit_base :=
            GREATEST(v_fin.net_result, 0)
            * COALESCE(v_agreement.investor_profit_allocation_pct, 0)
            / 100;

        v_recovered := LEAST(v_profit_base, v_opening_loss);

        v_baba_cut :=
            (v_profit_base - v_recovered)
            * COALESCE(v_agreement.baba_profit_cut_pct, 0)
            / 100;

        v_net_profit :=
            v_profit_base - v_recovered - v_baba_cut;

        v_current_loss :=
            GREATEST(-v_fin.net_result, 0)
            * (100 - v_baba_loss_pct) / 100
            * COALESCE(v_agreement.investor_loss_allocation_pct, 0)
            / 100;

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

    SELECT GREATEST(
        COALESCE((
            SELECT SUM(l.amount)
            FROM public.party_loss_ledger l
            JOIN public.project_settlements old_s
                ON old_s.id = l.settlement_id
            WHERE l.project_id = v_settlement.project_id
              AND l.party_type = 'owner'
              AND l.person_id IS NULL
              AND l.entry_type = 'loss_created'
              AND old_s.period_end < v_settlement.period_start
        ), 0)
        -
        COALESCE((
            SELECT SUM(link.amount)
            FROM public.party_loss_recovery_links link
            JOIN public.party_loss_ledger original
                ON original.id = link.original_loss_entry_id
            JOIN public.project_settlements old_s
                ON old_s.id = original.settlement_id
            WHERE original.project_id = v_settlement.project_id
              AND original.party_type = 'owner'
              AND original.person_id IS NULL
              AND old_s.period_end < v_settlement.period_start
        ), 0),
        0
    )
    INTO v_baba_opening_loss;

    v_baba_recovered :=
        LEAST(v_baba_gross_profit, v_baba_opening_loss);

    v_baba_current_loss :=
        GREATEST(-v_fin.net_result, 0)
        * v_baba_loss_pct / 100;

    IF v_baba_gross_profit > 0
       OR v_baba_opening_loss > 0
       OR v_baba_current_loss > 0 THEN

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
