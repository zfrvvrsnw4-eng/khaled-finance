-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.approve_project_settlement(p_settlement_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_settlement public.project_settlements%ROWTYPE;
    v_allocation public.settlement_allocations%ROWTYPE;
    v_recovery_id uuid;
    v_remaining numeric;
    v_available numeric;
    v_take numeric;
    v_loss record;
    v_total_investor_profit_due numeric(18,2);
    v_investor_payable_account uuid;
    v_investor_distribution_account uuid;
    v_accrual_entry_id uuid;
    v_accrual_description text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') <> 'owner' THEN
        RAISE EXCEPTION 'اعتماد التسويات متاح للمالك فقط';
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
        RAISE EXCEPTION 'يمكن اعتماد المسودات فقط';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.settlement_allocations
        WHERE settlement_id = p_settlement_id
    ) THEN
        RAISE EXCEPTION 'يجب حساب توزيع التسوية قبل اعتمادها';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.party_loss_ledger
        WHERE settlement_id = p_settlement_id
    ) THEN
        RAISE EXCEPTION 'توجد قيود خسائر مسجلة لهذه التسوية بالفعل';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.settlement_payments sp
        JOIN public.settlement_allocations sa ON sa.id = sp.allocation_id
        WHERE sa.settlement_id = p_settlement_id
    ) THEN
        RAISE EXCEPTION 'لا يمكن اعتماد تسوية لها مدفوعات مسجلة مسبقاً';
    END IF;

    FOR v_allocation IN
        SELECT *
        FROM public.settlement_allocations
        WHERE settlement_id = p_settlement_id
        ORDER BY party_type, person_id NULLS FIRST
    LOOP
        IF v_allocation.current_loss_share > 0 THEN
            INSERT INTO public.party_loss_ledger (
                project_id, party_type, person_id, settlement_id,
                entry_type, amount, description
            )
            VALUES (
                v_settlement.project_id,
                v_allocation.party_type,
                v_allocation.person_id,
                p_settlement_id,
                'loss_created',
                v_allocation.current_loss_share,
                'خسارة معتمدة ضمن التسوية'
            );
        END IF;

        IF v_allocation.loss_recovered_from_profit > 0 THEN
            v_remaining := v_allocation.loss_recovered_from_profit;

            INSERT INTO public.party_loss_ledger (
                project_id, party_type, person_id, settlement_id,
                entry_type, amount, description
            )
            VALUES (
                v_settlement.project_id,
                v_allocation.party_type,
                v_allocation.person_id,
                p_settlement_id,
                'loss_recovered',
                v_remaining,
                'استرداد خسائر من أرباح التسوية'
            )
            RETURNING id INTO v_recovery_id;

            FOR v_loss IN
                SELECT
                    l.id,
                    l.amount,
                    COALESCE((
                        SELECT SUM(link.amount)
                        FROM public.party_loss_recovery_links link
                        WHERE link.original_loss_entry_id = l.id
                    ), 0) AS recovered
                FROM public.party_loss_ledger l
                JOIN public.project_settlements prior
                  ON prior.id = l.settlement_id
                WHERE l.project_id = v_settlement.project_id
                  AND l.party_type = v_allocation.party_type
                  AND l.person_id IS NOT DISTINCT FROM v_allocation.person_id
                  AND l.entry_type = 'loss_created'
                  AND prior.status = 'approved'
                  AND prior.period_end < v_settlement.period_start
                ORDER BY prior.period_end, l.created_at, l.id
                FOR UPDATE OF l
            LOOP
                v_available := GREATEST(v_loss.amount - v_loss.recovered, 0);

                IF v_available > 0 THEN
                    v_take := LEAST(v_remaining, v_available);

                    INSERT INTO public.party_loss_recovery_links (
                        recovery_entry_id,
                        original_loss_entry_id,
                        amount
                    )
                    VALUES (
                        v_recovery_id,
                        v_loss.id,
                        v_take
                    );

                    v_remaining := v_remaining - v_take;
                END IF;

                EXIT WHEN v_remaining <= 0;
            END LOOP;

            IF v_remaining > 0 THEN
                RAISE EXCEPTION
                    'رصيد الخسائر السابقة غير كافٍ لتسجيل الاسترداد المطلوب';
            END IF;
        END IF;
    END LOOP;

    SELECT COALESCE(SUM(net_payable),0)
    INTO v_total_investor_profit_due
    FROM public.settlement_allocations
    WHERE settlement_id=p_settlement_id
      AND party_type='investor'
      AND net_payable>0;

    IF v_total_investor_profit_due>0.01 THEN
        PERFORM pg_advisory_xact_lock(hashtextextended('investor-profit-accrual:'||v_settlement.project_id::text,0));

        SELECT id INTO v_investor_payable_account
        FROM public.accounts
        WHERE project_id=v_settlement.project_id
          AND account_type='liability'
          AND account_category='investor_profit_payable'
          AND currency='EGP' AND normal_balance='credit'
          AND is_active
        ORDER BY created_at
        LIMIT 1
        FOR UPDATE;

        IF v_investor_payable_account IS NULL THEN
            INSERT INTO public.accounts(
                account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category
            )
            SELECT 'أرباح مستحقة للمستثمرين - '||p.project_name,
                   'liability',p.id,'EGP',0,true,'credit','investor_profit_payable'
            FROM public.projects p
            WHERE p.id=v_settlement.project_id
            RETURNING id INTO v_investor_payable_account;
        END IF;

        SELECT id INTO v_investor_distribution_account
        FROM public.accounts
        WHERE project_id=v_settlement.project_id
          AND account_type='equity'
          AND account_category='investor_profit_distribution'
          AND currency='EGP' AND normal_balance='credit'
          AND is_active
        ORDER BY created_at
        LIMIT 1
        FOR UPDATE;

        IF v_investor_distribution_account IS NULL THEN
            INSERT INTO public.accounts(
                account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category
            )
            SELECT 'توزيعات أرباح المستثمرين - '||p.project_name,
                   'equity',p.id,'EGP',0,true,'credit','investor_profit_distribution'
            FROM public.projects p
            WHERE p.id=v_settlement.project_id
            RETURNING id INTO v_investor_distribution_account;
        END IF;

        v_accrual_description:='إثبات أرباح المستثمرين المستحقة - التسوية '||
            v_settlement.period_start::text||' إلى '||v_settlement.period_end::text;
        INSERT INTO public.journal_entries(entry_date,description,status,transaction_id)
        VALUES(v_settlement.period_end,v_accrual_description,'draft',NULL)
        RETURNING id INTO v_accrual_entry_id;

        INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description)
        VALUES(v_accrual_entry_id,v_investor_distribution_account,v_total_investor_profit_due,0,'توزيع أرباح المستثمرين المعتمدة'),
              (v_accrual_entry_id,v_investor_payable_account,0,v_total_investor_profit_due,'إثبات التزام أرباح مستحقة للمستثمرين');

        PERFORM public.post_journal_entry(v_accrual_entry_id);
    END IF;

    UPDATE public.project_settlements
    SET
        status = 'approved',
        approved_at = now(),
        approved_by = auth.uid()
    WHERE id = p_settlement_id
      AND status = 'draft';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'تعذر اعتماد التسوية';
    END IF;
END;
$function$
;
