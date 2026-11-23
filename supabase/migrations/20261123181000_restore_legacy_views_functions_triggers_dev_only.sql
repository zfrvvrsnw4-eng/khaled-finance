-- Development-only restoration of legacy view, RPC, and trigger definitions.
-- These objects are copied from production schema metadata; no production rows are copied.
-- All legacy base tables already exist in the isolated development project, are RLS-enabled,
-- and have no authenticated/anon grants or policies. Financial RPCs remain uncallable by customers.
begin;
set local search_path = public, auth, extensions, pg_temp;
set local check_function_bodies = off;

create or replace view public.project_real_estate_financial_summary with (security_invoker=true) as  WITH transaction_totals AS (
         SELECT transactions.project_id,
            COALESCE(sum(transactions.amount) FILTER (WHERE transactions.transaction_type = 'expense'::text AND transactions.status = 'active'::text), 0::numeric)::numeric(18,2) AS total_expenses,
            COALESCE(sum(transactions.amount) FILTER (WHERE transactions.transaction_type = 'income'::text AND transactions.status = 'active'::text), 0::numeric)::numeric(18,2) AS total_income
           FROM transactions
          GROUP BY transactions.project_id
        ), unit_totals AS (
         SELECT project_units.project_id,
            count(*)::integer AS total_units,
            count(*) FILTER (WHERE project_units.status = 'available'::text)::integer AS available_units,
            count(*) FILTER (WHERE project_units.status = ANY (ARRAY['sold'::text, 'delivered'::text]))::integer AS sold_units,
            count(*) FILTER (WHERE project_units.status = 'reserved'::text)::integer AS reserved_units
           FROM project_units
          GROUP BY project_units.project_id
        ), sales_totals AS (
         SELECT u.project_id,
            COALESCE(sum(s.sale_price) FILTER (WHERE s.status = 'active'::text), 0::numeric)::numeric(18,2) AS contracted_sales,
            COALESCE(sum(COALESCE(r.collected, 0::numeric)), 0::numeric)::numeric(18,2) AS collected_sales
           FROM project_units u
             LEFT JOIN unit_sales s ON s.unit_id = u.id
             LEFT JOIN LATERAL ( SELECT sum(unit_sale_receipts.amount) AS collected
                   FROM unit_sale_receipts
                  WHERE unit_sale_receipts.sale_id = s.id AND unit_sale_receipts.status = 'completed'::text) r ON true
          GROUP BY u.project_id
        ), cost_totals AS (
         SELECT project_cost_entries.project_id,
            COALESCE(sum(project_cost_entries.amount) FILTER (WHERE project_cost_entries.cost_type = 'land'::text), 0::numeric)::numeric(18,2) AS land_cost,
            COALESCE(sum(project_cost_entries.amount) FILTER (WHERE project_cost_entries.cost_type = 'construction'::text), 0::numeric)::numeric(18,2) AS construction_cost,
            COALESCE(sum(project_cost_entries.amount) FILTER (WHERE project_cost_entries.cost_type <> ALL (ARRAY['land'::text, 'construction'::text])), 0::numeric)::numeric(18,2) AS other_classified_cost
           FROM project_cost_entries
          GROUP BY project_cost_entries.project_id
        )
 SELECT p.id AS project_id,
    COALESCE(ut.total_units, 0) AS total_units,
    COALESCE(ut.available_units, 0) AS available_units,
    COALESCE(ut.sold_units, 0) AS sold_units,
    COALESCE(st.contracted_sales, 0::numeric)::numeric(18,2) AS contracted_sales,
    COALESCE(st.collected_sales, 0::numeric)::numeric(18,2) AS collected_sales,
    (COALESCE(st.contracted_sales, 0::numeric) - COALESCE(st.collected_sales, 0::numeric))::numeric(18,2) AS receivables,
    COALESCE(tt.total_expenses, 0::numeric)::numeric(18,2) AS total_expenses,
    COALESCE(tt.total_income, 0::numeric)::numeric(18,2) AS total_income,
    (COALESCE(tt.total_income, 0::numeric) - COALESCE(tt.total_expenses, 0::numeric))::numeric(18,2) AS cash_basis_net,
    COALESCE(ct.land_cost, 0::numeric)::numeric(18,2) AS land_cost,
    COALESCE(ct.construction_cost, 0::numeric)::numeric(18,2) AS construction_cost,
    COALESCE(ct.other_classified_cost, 0::numeric)::numeric(18,2) AS other_classified_cost,
    (COALESCE(st.contracted_sales, 0::numeric) - COALESCE(tt.total_expenses, 0::numeric))::numeric(18,2) AS projected_profit,
    (COALESCE(st.collected_sales, 0::numeric) - COALESCE(tt.total_expenses, 0::numeric))::numeric(18,2) AS collected_cash_net,
    COALESCE(ut.reserved_units, 0) AS reserved_units
   FROM projects p
     LEFT JOIN transaction_totals tt ON tt.project_id = p.id
     LEFT JOIN unit_totals ut ON ut.project_id = p.id
     LEFT JOIN sales_totals st ON st.project_id = p.id
     LEFT JOIN cost_totals ct ON ct.project_id = p.id;;

create or replace view public.project_unit_sales_summary with (security_invoker=true) as  WITH unit_totals AS (
         SELECT project_units.project_id,
            count(*)::integer AS total_units,
            count(*) FILTER (WHERE project_units.status = 'available'::text)::integer AS available_units,
            count(*) FILTER (WHERE project_units.status = ANY (ARRAY['sold'::text, 'delivered'::text]))::integer AS sold_units
           FROM project_units
          GROUP BY project_units.project_id
        ), sales_totals AS (
         SELECT u.project_id,
            COALESCE(sum(s.sale_price) FILTER (WHERE s.status = 'active'::text), 0::numeric)::numeric(18,2) AS contracted_sales,
            COALESCE(sum(COALESCE(r.collected, 0::numeric)), 0::numeric)::numeric(18,2) AS collected_sales
           FROM project_units u
             LEFT JOIN unit_sales s ON s.unit_id = u.id
             LEFT JOIN LATERAL ( SELECT sum(unit_sale_receipts.amount) AS collected
                   FROM unit_sale_receipts
                  WHERE unit_sale_receipts.sale_id = s.id AND unit_sale_receipts.status = 'completed'::text) r ON true
          GROUP BY u.project_id
        )
 SELECT p.id AS project_id,
    COALESCE(ut.total_units, 0) AS total_units,
    COALESCE(ut.available_units, 0) AS available_units,
    COALESCE(ut.sold_units, 0) AS sold_units,
    COALESCE(st.contracted_sales, 0::numeric)::numeric(18,2) AS contracted_sales,
    COALESCE(st.collected_sales, 0::numeric)::numeric(18,2) AS collected_sales,
    (COALESCE(st.contracted_sales, 0::numeric) - COALESCE(st.collected_sales, 0::numeric))::numeric(18,2) AS receivables
   FROM projects p
     LEFT JOIN unit_totals ut ON ut.project_id = p.id
     LEFT JOIN sales_totals st ON st.project_id = p.id;;

create or replace view public.unit_customer_statement with (security_invoker=true) as  SELECT event_id,
    source_type,
    source_id,
    project_id,
    unit_id,
    sale_id,
    reservation_id,
    event_date,
    event_type,
    direction,
    amount,
    paid_amount,
    remaining_amount,
    description,
    account_name,
    status,
    buyer_name,
    buyer_phone,
    unit_code,
    installment_no,
    due_date
   FROM unit_customer_statement_events
  WHERE source_type <> 'reservation_application'::text AND (source_type <> 'sale_receipt'::text OR status = 'completed'::text);;

create or replace view public.unit_customer_statement_events with (security_invoker=true) as  SELECT 'reservation:'::text || r.id::text AS event_id,
    'reservation_agreement'::text AS source_type,
    r.id AS source_id,
    u.project_id,
    u.id AS unit_id,
    NULL::uuid AS sale_id,
    r.id AS reservation_id,
    r.reservation_date::timestamp with time zone AS event_date,
    'اتفاق حجز'::text AS event_type,
    'memo'::text AS direction,
    r.deposit_agreed AS amount,
    0::numeric(18,2) AS paid_amount,
    r.deposit_agreed AS remaining_amount,
    COALESCE(r.notes, 'قيمة العربون المتفق عليها - ليست تحصيلاً'::text) AS description,
    NULL::text AS account_name,
    r.status,
    r.customer_name AS buyer_name,
    r.customer_phone AS buyer_phone,
    u.unit_code,
    NULL::integer AS installment_no,
    NULL::date AS due_date
   FROM unit_reservations r
     JOIN project_units u ON u.id = r.unit_id
UNION ALL
 SELECT 'deposit:'::text || d.id::text AS event_id,
    'reservation_deposit'::text AS source_type,
    d.id AS source_id,
    u.project_id,
    u.id AS unit_id,
    NULL::uuid AS sale_id,
    r.id AS reservation_id,
    d.receipt_date AS event_date,
    'تحصيل عربون حجز'::text AS event_type,
    'in'::text AS direction,
    d.amount,
    d.amount AS paid_amount,
    0::numeric(18,2) AS remaining_amount,
    COALESCE(d.notes, 'تحصيل فعلي للعربون'::text) AS description,
    a.account_name,
    'completed'::text AS status,
    r.customer_name AS buyer_name,
    r.customer_phone AS buyer_phone,
    u.unit_code,
    NULL::integer AS installment_no,
    NULL::date AS due_date
   FROM unit_reservation_deposits d
     JOIN unit_reservations r ON r.id = d.reservation_id
     JOIN project_units u ON u.id = r.unit_id
     LEFT JOIN accounts a ON a.id = d.account_id
UNION ALL
 SELECT 'refund:'::text || f.id::text AS event_id,
    'reservation_refund'::text AS source_type,
    f.id AS source_id,
    u.project_id,
    u.id AS unit_id,
    NULL::uuid AS sale_id,
    r.id AS reservation_id,
    f.refund_date AS event_date,
    'رد عربون الحجز'::text AS event_type,
    'out'::text AS direction,
    f.amount,
    0::numeric(18,2) AS paid_amount,
    f.amount AS remaining_amount,
    COALESCE(f.notes, 'رد نقدي للعربون'::text) AS description,
    a.account_name,
    'completed'::text AS status,
    r.customer_name AS buyer_name,
    r.customer_phone AS buyer_phone,
    u.unit_code,
    NULL::integer AS installment_no,
    NULL::date AS due_date
   FROM unit_reservation_deposit_refunds f
     JOIN unit_reservation_deposits d ON d.id = f.deposit_id
     JOIN unit_reservations r ON r.id = d.reservation_id
     JOIN project_units u ON u.id = r.unit_id
     LEFT JOIN accounts a ON a.id = f.account_id
UNION ALL
 SELECT 'application:'::text || ap.id::text AS event_id,
    'reservation_application'::text AS source_type,
    ap.id AS source_id,
    u.project_id,
    u.id AS unit_id,
    s.id AS sale_id,
    r.id AS reservation_id,
    ap.created_at AS event_date,
    'تسوية العربون على عقد البيع'::text AS event_type,
    'noncash'::text AS direction,
    ap.amount,
    0::numeric(18,2) AS paid_amount,
    0::numeric(18,2) AS remaining_amount,
    'إعادة تصنيف التزام العربون إلى دفعة على عقد البيع دون حركة نقدية جديدة'::text AS description,
    NULL::text AS account_name,
    'completed'::text AS status,
    s.buyer_name,
    s.buyer_phone,
    u.unit_code,
    NULL::integer AS installment_no,
    NULL::date AS due_date
   FROM unit_reservation_deposit_applications ap
     JOIN unit_sales s ON s.id = ap.sale_id
     JOIN project_units u ON u.id = s.unit_id
     JOIN unit_reservation_deposits d ON d.id = ap.deposit_id
     JOIN unit_reservations r ON r.id = d.reservation_id
UNION ALL
 SELECT 'sale:'::text || s.id::text AS event_id,
    'sale_contract'::text AS source_type,
    s.id AS source_id,
    u.project_id,
    u.id AS unit_id,
    s.id AS sale_id,
    r.id AS reservation_id,
    s.contract_date::timestamp with time zone AS event_date,
    'عقد بيع وحدة'::text AS event_type,
    'due'::text AS direction,
    s.sale_price AS amount,
    0::numeric(18,2) AS paid_amount,
    GREATEST(s.sale_price - COALESCE(rc.collected, 0::numeric), 0::numeric)::numeric(18,2) AS remaining_amount,
    COALESCE(s.notes, 'قيمة تعاقدية وليست تحصيلاً نقدياً'::text) AS description,
    NULL::text AS account_name,
    s.status,
    s.buyer_name,
    s.buyer_phone,
    u.unit_code,
    NULL::integer AS installment_no,
    NULL::date AS due_date
   FROM unit_sales s
     JOIN project_units u ON u.id = s.unit_id
     LEFT JOIN LATERAL ( SELECT sum(x.amount) AS collected
           FROM unit_sale_receipts x
          WHERE x.sale_id = s.id AND x.status = 'completed'::text) rc ON true
     LEFT JOIN LATERAL ( SELECT rr.id
           FROM unit_reservation_deposit_applications aa
             JOIN unit_reservation_deposits dd ON dd.id = aa.deposit_id
             JOIN unit_reservations rr ON rr.id = dd.reservation_id
          WHERE aa.sale_id = s.id
         LIMIT 1) r ON true
UNION ALL
 SELECT 'sale_receipt:'::text || sr.id::text AS event_id,
    'sale_receipt'::text AS source_type,
    sr.id AS source_id,
    u.project_id,
    u.id AS unit_id,
    s.id AS sale_id,
    NULL::uuid AS reservation_id,
    sr.receipt_date AS event_date,
        CASE
            WHEN COALESCE(sr.reference_number, ''::text) ~~ 'RESERVATION-%'::text THEN 'دفعة محولة من عربون الحجز'::text
            ELSE 'تحصيل نقدي على عقد البيع'::text
        END AS event_type,
        CASE
            WHEN COALESCE(sr.reference_number, ''::text) ~~ 'RESERVATION-%'::text THEN 'noncash'::text
            ELSE 'in'::text
        END AS direction,
    sr.amount,
        CASE
            WHEN COALESCE(sr.reference_number, ''::text) ~~ 'RESERVATION-%'::text THEN 0::numeric
            ELSE sr.amount
        END::numeric(18,2) AS paid_amount,
    0::numeric(18,2) AS remaining_amount,
    COALESCE(sr.notes, 'دفعة على عقد البيع'::text) AS description,
    a.account_name,
    sr.status,
    s.buyer_name,
    s.buyer_phone,
    u.unit_code,
    NULL::integer AS installment_no,
    NULL::date AS due_date
   FROM unit_sale_receipts sr
     JOIN unit_sales s ON s.id = sr.sale_id
     JOIN project_units u ON u.id = s.unit_id
     LEFT JOIN accounts a ON a.id = sr.account_id
UNION ALL
 SELECT 'installment:'::text || b.installment_id::text AS event_id,
    'installment_due'::text AS source_type,
    b.installment_id AS source_id,
    b.project_id,
    b.unit_id,
    b.sale_id,
    NULL::uuid AS reservation_id,
    b.due_date::timestamp with time zone AS event_date,
    'قسط مستحق'::text AS event_type,
    'due'::text AS direction,
    b.amount,
    b.paid_amount,
    b.remaining_amount,
    COALESCE('القسط رقم '::text || b.installment_no::text, ''::text) AS description,
    NULL::text AS account_name,
    b.payment_status AS status,
    b.buyer_name,
    b.buyer_phone,
    b.unit_code,
    b.installment_no,
    b.due_date
   FROM unit_installment_balances b;;

create or replace view public.unit_installment_balances with (security_invoker=true) as  SELECT i.id AS installment_id,
    i.sale_id,
    s.unit_id,
    u.project_id,
    u.unit_code,
    s.buyer_name,
    s.buyer_phone,
    i.installment_no,
    i.due_date,
    i.amount,
    COALESCE(sum(a.amount), 0::numeric)::numeric(18,2) AS paid_amount,
    GREATEST(i.amount - COALESCE(sum(a.amount), 0::numeric), 0::numeric)::numeric(18,2) AS remaining_amount,
        CASE
            WHEN COALESCE(sum(a.amount), 0::numeric) >= i.amount THEN 'paid'::text
            WHEN i.due_date < CURRENT_DATE THEN 'overdue'::text
            ELSE 'scheduled'::text
        END AS payment_status
   FROM unit_installments i
     JOIN unit_sales s ON s.id = i.sale_id AND s.status = 'active'::text
     JOIN project_units u ON u.id = s.unit_id
     LEFT JOIN unit_installment_allocations a ON a.installment_id = i.id
  GROUP BY i.id, s.id, u.id;;

CREATE OR REPLACE FUNCTION public.allocate_unit_receipt_to_installments()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare v_remaining numeric(18,2); v_inst record; v_alloc numeric(18,2);
begin
 if new.status <> 'completed' then return new; end if;
 v_remaining := new.amount;
 for v_inst in
  select i.id, i.amount - coalesce((
    select sum(a.amount) from public.unit_installment_allocations a where a.installment_id=i.id
  ),0) as balance
  from public.unit_installments i
  where i.sale_id=new.sale_id
    and i.amount > coalesce((select sum(a.amount) from public.unit_installment_allocations a where a.installment_id=i.id),0)
  order by i.due_date,i.installment_no
  for update of i
 loop
  exit when v_remaining <= 0;
  v_alloc := least(v_remaining,v_inst.balance);
  insert into public.unit_installment_allocations(installment_id,receipt_id,amount)
  values(v_inst.id,new.id,v_alloc);
  v_remaining := v_remaining-v_alloc;
 end loop;
 return new;
end;
$function$
;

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

CREATE OR REPLACE FUNCTION public.can_prepare_settlement(p_settlement_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    RETURN NOT EXISTS (
        SELECT 1
        FROM public.party_loss_ledger
        WHERE settlement_id = p_settlement_id
    )
    AND NOT EXISTS (
        SELECT 1
        FROM public.settlement_payments sp
        JOIN public.settlement_allocations sa
          ON sa.id = sp.allocation_id
        WHERE sa.settlement_id = p_settlement_id
    );
END;
$function$
;

CREATE OR REPLACE FUNCTION public.cancel_transaction(p_transaction_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_transaction public.transactions%ROWTYPE;
    v_reversal_entry_id uuid;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') <> 'owner' THEN
        RAISE EXCEPTION 'إلغاء الحركات متاح للمالك فقط';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) < 3 THEN
        RAISE EXCEPTION 'يجب إدخال سبب واضح للإلغاء';
    END IF;

    SELECT *
    INTO v_transaction
    FROM public.transactions
    WHERE id = p_transaction_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'الحركة غير موجودة';
    END IF;

    IF v_transaction.status <> 'active' THEN
        RAISE EXCEPTION 'الحركة ليست نشطة أو سبق إلغاؤها';
    END IF;

    IF EXISTS (SELECT 1 FROM public.settlement_payments sp WHERE sp.transaction_id = p_transaction_id)
       OR EXISTS (SELECT 1 FROM public.project_closure_payments cp WHERE cp.transaction_id = p_transaction_id) THEN
        RAISE EXCEPTION 'لا يمكن إلغاء صرف مرتبط بتسوية من شاشة الحركات؛ يجب تنفيذ عكس صرف مخصص حتى لا يختلف رصيد المستثمر عن سجل المدفوعات';
    END IF;

    v_reversal_entry_id :=
        public.reverse_transaction_journal(
            p_transaction_id,
            p_reason
        );

    UPDATE public.transactions
    SET status = 'cancelled'
    WHERE id = p_transaction_id;

    INSERT INTO public.transaction_audit_log (
        transaction_id,
        action,
        old_data,
        new_data,
        reason,
        performed_by
    )
    VALUES (
        p_transaction_id,
        'cancelled',
        to_jsonb(v_transaction),
        jsonb_build_object(
            'status', 'cancelled',
            'reversal_journal_entry_id', v_reversal_entry_id
        ),
        trim(p_reason),
        auth.uid()
    );

    RETURN v_reversal_entry_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.close_project_after_reconciliation(p_project_id uuid, p_final_settlement_id uuid, p_closing_date date, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_project public.projects%ROWTYPE;
  v_settlement public.project_settlements%ROWTYPE;
  v_closure_id uuid;
  v_capital_outstanding numeric(18,2);
  v_investor_profit_outstanding numeric(18,2);
  v_unrecovered_losses numeric(18,2);
  v_owner_profit_due numeric(18,2);
  v_capital_returned numeric(18,2);
  v_project_cash_available numeric(18,2);
  v_owner_payable_account uuid;
  v_owner_distribution_account uuid;
  v_owner_accrual_entry uuid;
  v_owner_accrual_description text;
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN
    RAISE EXCEPTION 'إقفال المشروع متاح للمالك فقط';
  END IF;
  IF p_project_id IS NULL OR p_final_settlement_id IS NULL OR p_closing_date IS NULL THEN
    RAISE EXCEPTION 'بيانات الإقفال غير مكتملة';
  END IF;

  SELECT * INTO v_project FROM public.projects WHERE id=p_project_id FOR UPDATE;
  IF NOT FOUND OR v_project.status<>'active' THEN
    RAISE EXCEPTION 'المشروع غير موجود أو ليس نشطًا';
  END IF;

  IF EXISTS(
    SELECT 1 FROM public.project_units
    WHERE project_id=p_project_id AND status IN ('available','reserved')
  ) THEN
    RAISE EXCEPTION 'لا يمكن إقفال المشروع العقاري قبل بيع أو تسوية كل الوحدات المتاحة والمحجوزة';
  END IF;
  IF EXISTS(
    SELECT 1 FROM public.unit_sales s
    JOIN public.project_units u ON u.id=s.unit_id
    WHERE u.project_id=p_project_id AND s.status='active'
      AND s.sale_price > COALESCE((
        SELECT SUM(r.amount) FROM public.unit_sale_receipts r
        WHERE r.sale_id=s.id AND r.status='completed'
      ),0)+0.01
  ) THEN
    RAISE EXCEPTION 'لا يمكن إقفال المشروع العقاري مع وجود مبالغ مستحقة على المشترين';
  END IF;

  IF EXISTS(SELECT 1 FROM public.project_closures WHERE project_id=p_project_id) THEN

    RAISE EXCEPTION 'تم إقفال المشروع مسبقًا';
  END IF;

  SELECT * INTO v_settlement FROM public.project_settlements
  WHERE id=p_final_settlement_id AND project_id=p_project_id FOR UPDATE;
  IF NOT FOUND OR v_settlement.status<>'approved' OR v_settlement.period_end<>p_closing_date THEN
    RAISE EXCEPTION 'يجب اختيار تسوية نهائية معتمدة تنتهي في تاريخ الإقفال';
  END IF;
  IF EXISTS(SELECT 1 FROM public.project_settlements WHERE project_id=p_project_id AND status='draft') THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود تسويات مسودة غير معتمدة';
  END IF;
  IF EXISTS(SELECT 1 FROM public.project_settlements WHERE project_id=p_project_id AND status='approved' AND period_end>p_closing_date) THEN
    RAISE EXCEPTION 'توجد تسوية معتمدة بعد تاريخ الإقفال';
  END IF;
  IF EXISTS(
    SELECT 1 FROM public.project_settlements a
    JOIN public.project_settlements b ON b.project_id=a.project_id AND b.id>a.id
    WHERE a.project_id=p_project_id
      AND a.status='approved' AND b.status='approved'
      AND a.period_start<=b.period_end AND b.period_start<=a.period_end
  ) THEN
    RAISE EXCEPTION 'لا يمكن إقفال المشروع لوجود فترات تسوية معتمدة متداخلة';
  END IF;


  IF EXISTS(
    SELECT 1 FROM public.agreements a
    WHERE a.project_id=p_project_id
      AND ((NOT a.is_terminated AND a.valid_to IS NULL) OR a.valid_to>p_closing_date)
  ) THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود اتفاقيات مستثمرين سارية بعد تاريخ الإقفال';
  END IF;

  IF EXISTS(
    SELECT 1 FROM public.transactions t
    WHERE t.project_id=p_project_id AND t.status='active'
      AND t.transaction_date::date>p_closing_date
  ) THEN
    RAISE EXCEPTION 'توجد حركات مالية بتاريخ بعد تاريخ الإقفال';
  END IF;

  IF EXISTS(
    SELECT 1 FROM public.transactions t
    WHERE t.project_id=p_project_id AND t.status='active'
      AND t.transaction_type IN ('income','expense')
      AND t.transaction_date::date<=p_closing_date
      AND NOT EXISTS(
        SELECT 1 FROM public.project_settlements s
        WHERE s.project_id=p_project_id AND s.status='approved'
          AND t.transaction_date::date BETWEEN s.period_start AND s.period_end
      )
  ) THEN
    RAISE EXCEPTION 'توجد إيرادات أو مصروفات لم تدخل في أي تسوية معتمدة';
  END IF;

  SELECT COALESCE(SUM(ABS(person_capital)),0) INTO v_capital_outstanding
  FROM(
    SELECT person_id,
      SUM(CASE WHEN transaction_type='investment' THEN amount WHEN transaction_type='withdrawal' THEN -amount ELSE 0 END) person_capital
    FROM public.transactions
    WHERE project_id=p_project_id AND status='active'
      AND transaction_type IN ('investment','withdrawal')
    GROUP BY person_id
  ) balances
  WHERE ABS(person_capital)>0.01;
  IF v_capital_outstanding>0.01 THEN
    RAISE EXCEPTION 'لا يمكن الإقفال قبل تسوية رأس مال كل مستثمر. إجمالي الرصيد غير المسوى: %',v_capital_outstanding;
  END IF;

  SELECT COALESCE(SUM(GREATEST(
    a.net_payable-COALESCE((
      SELECT SUM(sp.amount) FROM public.settlement_payments sp
      WHERE sp.allocation_id=a.id AND sp.payment_type='profit_payout' AND sp.status='completed'
    ),0),0)),0)
  INTO v_investor_profit_outstanding
  FROM public.settlement_allocations a
  JOIN public.project_settlements s ON s.id=a.settlement_id
  WHERE s.project_id=p_project_id AND s.status='approved' AND a.party_type='investor';
  IF v_investor_profit_outstanding>0.01 THEN
    RAISE EXCEPTION 'لا يمكن الإقفال قبل صرف مستحقات المستثمرين. المتبقي: %',v_investor_profit_outstanding;
  END IF;

  SELECT COALESCE(SUM(GREATEST(losses.total-COALESCE(recoveries.total,0),0)),0)
  INTO v_unrecovered_losses
  FROM(
    SELECT l.party_type,l.person_id,SUM(l.amount) total
    FROM public.party_loss_ledger l
    JOIN public.project_settlements s ON s.id=l.settlement_id
    WHERE l.project_id=p_project_id AND l.entry_type='loss_created' AND s.status='approved'
    GROUP BY l.party_type,l.person_id
  ) losses
  LEFT JOIN(
    SELECT original.party_type,original.person_id,SUM(link.amount) total
    FROM public.party_loss_recovery_links link
    JOIN public.party_loss_ledger original ON original.id=link.original_loss_entry_id
    JOIN public.party_loss_ledger recovery ON recovery.id=link.recovery_entry_id
    JOIN public.project_settlements rs ON rs.id=recovery.settlement_id
    JOIN public.project_settlements os ON os.id=original.settlement_id
    WHERE original.project_id=p_project_id AND original.entry_type='loss_created'
      AND recovery.entry_type='loss_recovered' AND rs.status='approved' AND os.status='approved'
    GROUP BY original.party_type,original.person_id
  ) recoveries USING(party_type,person_id);
  IF v_unrecovered_losses>0.01 THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود خسائر غير مستردة على الأطراف. المتبقي: %',v_unrecovered_losses;
  END IF;

  IF EXISTS(
    SELECT a.id FROM public.accounts a
    LEFT JOIN public.journal_lines jl ON jl.account_id=a.id
    LEFT JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
    WHERE a.project_id=p_project_id AND a.account_type='project_funds'
    GROUP BY a.id,a.opening_balance
    HAVING a.normal_balance<>'debit'
      OR ABS(a.opening_balance+COALESCE(SUM(jl.debit-jl.credit) FILTER(WHERE je.status='posted'),0))>0.01
  ) THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود رصيد متبقٍ أو طبيعة غير صحيحة في حساب أموال المشروع';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.accounts a
    WHERE a.project_id=p_project_id
      AND a.account_type IN ('project_funds','cash','bank')
      AND a.currency<>'EGP'
  ) THEN
    RAISE EXCEPTION 'إقفال المشروع يتطلب توحيد عملة حسابات أموال المشروع والخزينة والبنك إلى الجنيه المصري';
  END IF;

  SELECT COALESCE(SUM(a.opening_balance+COALESCE(movement.balance,0)),0)
  INTO v_project_cash_available
  FROM public.accounts a
  LEFT JOIN LATERAL(
    SELECT SUM(jl.debit-jl.credit) balance
    FROM public.journal_lines jl
    JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
    WHERE jl.account_id=a.id
  ) movement ON true
  WHERE a.project_id=p_project_id AND a.account_type IN ('cash','bank') AND a.is_active=true;

  IF EXISTS(
    SELECT a.id FROM public.accounts a
    LEFT JOIN public.journal_lines jl ON jl.account_id=a.id
    LEFT JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
    WHERE a.project_id=p_project_id AND a.account_type IN ('cash','bank')
    GROUP BY a.id,a.opening_balance,a.is_active,a.account_name
    HAVING (a.is_active AND a.normal_balance<>'debit')
      OR (a.is_active AND a.account_name ILIKE '%test%')
      OR (a.is_active AND a.opening_balance+COALESCE(SUM(jl.debit-jl.credit) FILTER(WHERE je.status='posted'),0)<-0.01)
      OR (NOT a.is_active AND ABS(a.opening_balance+COALESCE(SUM(jl.debit-jl.credit) FILTER(WHERE je.status='posted'),0))>0.01)
  ) THEN
    RAISE EXCEPTION 'يوجد حساب خزينة أو بنك تجريبي أو غير نشط أو برصيد سالب/طبيعة غير صحيحة';
  END IF;

  SELECT COALESCE(SUM(a.net_payable),0) INTO v_owner_profit_due
  FROM public.settlement_allocations a
  JOIN public.project_settlements s ON s.id=a.settlement_id
  WHERE s.project_id=p_project_id AND s.status='approved' AND a.party_type='owner';

  IF ABS(v_project_cash_available-v_owner_profit_due)>0.01 THEN
    RAISE EXCEPTION 'يجب تسوية رصيد خزينة المشروع مع مستحق المالك قبل الإقفال. المتاح: %، المستحق: %',v_project_cash_available,v_owner_profit_due;
  END IF;

  SELECT COALESCE(SUM(amount),0) INTO v_capital_returned
  FROM public.transactions
  WHERE project_id=p_project_id AND status='active' AND transaction_type='withdrawal';

  INSERT INTO public.project_closures(
    project_id,final_settlement_id,closing_date,capital_returned,owner_profit_due,notes,closed_by
  ) VALUES(
    p_project_id,p_final_settlement_id,p_closing_date,v_capital_returned,v_owner_profit_due,NULLIF(btrim(p_notes),''),auth.uid()
  ) RETURNING id INTO v_closure_id;

  IF v_owner_profit_due > 0.01 THEN
    SELECT id INTO v_owner_payable_account FROM public.accounts
    WHERE project_id=p_project_id AND account_type='liability'
      AND account_category='owner_profit_payable' AND currency='EGP' AND normal_balance='credit' AND is_active
    ORDER BY created_at LIMIT 1 FOR UPDATE;
    IF v_owner_payable_account IS NULL THEN
      INSERT INTO public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category)
      SELECT 'مستحقات المالك - '||p.project_name,'liability',p.id,'EGP',0,true,'credit','owner_profit_payable'
      FROM public.projects p WHERE p.id=p_project_id
      RETURNING id INTO v_owner_payable_account;
    END IF;
    SELECT id INTO v_owner_distribution_account FROM public.accounts
    WHERE project_id=p_project_id AND account_type='equity'
      AND account_category='owner_profit_distribution' AND currency='EGP' AND normal_balance='credit' AND is_active
    ORDER BY created_at LIMIT 1 FOR UPDATE;
    IF v_owner_distribution_account IS NULL THEN
      INSERT INTO public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,normal_balance,account_category)
      SELECT 'توزيعات أرباح المالك - '||p.project_name,'equity',p.id,'EGP',0,true,'credit','owner_profit_distribution'
      FROM public.projects p WHERE p.id=p_project_id
      RETURNING id INTO v_owner_distribution_account;
    END IF;
    v_owner_accrual_description:='إثبات مستحقات أرباح المالك عند إقفال المشروع - '||p_closing_date::text;
    INSERT INTO public.journal_entries(entry_date,description,status,transaction_id)
    VALUES(p_closing_date,v_owner_accrual_description,'draft',NULL)
    RETURNING id INTO v_owner_accrual_entry;
    INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description)
    VALUES(v_owner_accrual_entry,v_owner_distribution_account,v_owner_profit_due,0,'توزيع أرباح المالك عند إقفال المشروع'),
          (v_owner_accrual_entry,v_owner_payable_account,0,v_owner_profit_due,'إثبات التزام مستحق للمالك');
    PERFORM public.post_journal_entry(v_owner_accrual_entry);
  END IF;

  UPDATE public.projects SET status='completed' WHERE id=p_project_id AND status='active';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر تغيير حالة المشروع إلى مكتمل'; END IF;
  RETURN v_closure_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.convert_active_reservations_on_unit_sale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_res public.unit_reservations%rowtype; v_unit public.project_units%rowtype; v_deposit public.unit_reservation_deposits%rowtype;
 v_liability public.accounts%rowtype; v_revenue public.accounts%rowtype;
 v_refunded numeric(18,2); v_apply numeric(18,2); v_total_applied numeric(18,2):=0;
 v_existing_receipts numeric(18,2):=0; v_liability_balance numeric(18,2);
 v_tx uuid; v_entry uuid; v_receipt uuid; v_request uuid; v_description text;
begin
 if new.status<>'active' or (tg_op<>'INSERT' and old.status is not distinct from new.status) then return new; end if;
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتحويل الحجز إلى عقد بيع'; end if;
 select * into v_res from public.unit_reservations where unit_id=new.unit_id and status='active' for update;
 if not found then return new; end if;
 select * into v_unit from public.project_units where id=new.unit_id;
 if not found then raise exception 'الوحدة المرتبطة بعقد البيع غير موجودة'; end if;
 select coalesce(sum(r.amount),0) into v_existing_receipts from public.unit_sale_receipts r where r.sale_id=new.id and r.status='completed';
 for v_deposit in select * from public.unit_reservation_deposits where reservation_id=v_res.id order by receipt_date,id for update loop
   select coalesce(sum(x.amount),0) into v_refunded from public.unit_reservation_deposit_refunds x where x.deposit_id=v_deposit.id;
   v_apply:=greatest(v_deposit.amount-v_refunded,0);
   if v_apply<=0 then continue; end if;
   v_total_applied:=v_total_applied+v_apply;
   if v_total_applied+v_existing_receipts>new.sale_price then raise exception 'صافي العربون بعد الاستردادات أكبر من قيمة عقد البيع. يجب رد الفرق قبل تسجيل البيع'; end if;
   select * into v_liability from public.accounts where id=v_deposit.liability_account_id and is_active for update;
   if not found or v_liability.account_type<>'liability' or v_liability.normal_balance<>'credit' or v_liability.project_id is distinct from v_unit.project_id or v_liability.currency<>'EGP' then raise exception 'حساب التزام العربون غير صالح أو غير نشط'; end if;
   select v_liability.opening_balance+coalesce(sum(jl.credit-jl.debit),0) into v_liability_balance from public.journal_lines jl join public.journal_entries je on je.id=jl.journal_entry_id where jl.account_id=v_liability.id and je.status='posted';
   if v_liability_balance<v_apply then raise exception 'رصيد التزام العربون غير كافٍ لترحيله إلى عقد البيع'; end if;
   select * into v_revenue from public.accounts where project_id=v_unit.project_id and account_type='revenue' and normal_balance='credit' and currency='EGP' and is_active and account_name not ilike '%test%' and account_name not ilike '%تجريب%' order by created_at limit 1 for update;
   if not found then raise exception 'أنشئ حساب إيرادات نشطًا للمشروع قبل تحويل العربون إلى دفعة بيع'; end if;
   v_description:='ترحيل عربون حجز إلى دفعة بيع الوحدة '||v_unit.unit_code||' - '||v_res.customer_name;
   v_request:=gen_random_uuid();
   insert into public.transactions(transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,request_id)
   values('transfer',v_apply,now(),v_description,v_unit.project_id,null,v_liability.id,v_revenue.id,v_request) returning id into v_tx;
   insert into public.journal_entries(entry_date,description,status,transaction_id) values(now(),v_description,'draft',v_tx) returning id into v_entry;
   insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description) values(v_entry,v_liability.id,v_apply,0,v_description),(v_entry,v_revenue.id,0,v_apply,v_description);
   update public.journal_entries set status='posted' where id=v_entry and status='draft';
   if not found then raise exception 'فشل ترحيل قيد تسوية العربون'; end if;
   insert into public.unit_sale_receipts(sale_id,account_id,amount,receipt_date,reference_number,notes,request_id,transaction_id,status)
   values(new.id,v_deposit.account_id,v_apply,now(),'RESERVATION-'||v_res.id::text,'دفعة محولة من عربون الحجز',gen_random_uuid(),v_tx,'completed') returning id into v_receipt;
   insert into public.unit_reservation_deposit_applications(deposit_id,sale_id,amount,receipt_id,transaction_id) values(v_deposit.id,new.id,v_apply,v_receipt,v_tx);
 end loop;
 update public.unit_reservations set status='converted',updated_at=now() where id=v_res.id and status='active';
 return new;
end;
$function$
;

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

CREATE OR REPLACE FUNCTION public.current_user_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT role
    FROM public.user_profiles
    WHERE user_id = (SELECT auth.uid())
    LIMIT 1;
$function$
;

CREATE OR REPLACE FUNCTION public.edit_transaction(p_transaction_id uuid, p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_reason text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_original public.transactions%ROWTYPE;
    v_replacement public.transactions%ROWTYPE;
    v_replacement_id uuid;
    v_reversal_entry_id uuid;
    v_existing_id uuid;
    v_audit_id uuid;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '')
       NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مصرح لك بتعديل الحركات';
    END IF;

    IF p_transaction_id IS NULL THEN
        RAISE EXCEPTION 'رقم الحركة الأصلية مطلوب';
    END IF;

    IF p_request_id IS NULL THEN
        RAISE EXCEPTION 'رقم طلب التعديل مطلوب';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) < 3 THEN
        RAISE EXCEPTION 'يجب إدخال سبب واضح للتعديل';
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended(p_request_id::text, 0)
    );

    SELECT id
    INTO v_existing_id
    FROM public.transactions
    WHERE request_id = p_request_id;

    IF FOUND THEN
        SELECT id
        INTO v_audit_id
        FROM public.transaction_audit_log
        WHERE transaction_id = p_transaction_id
          AND action = 'edited'
          AND new_data->>'request_id' = p_request_id::text
          AND new_data->>'replacement_transaction_id'
              = v_existing_id::text;

        IF FOUND THEN
            RETURN v_existing_id;
        END IF;

        RAISE EXCEPTION 'رقم الطلب مستخدم في عملية أخرى';
    END IF;

    SELECT *
    INTO v_original
    FROM public.transactions
    WHERE id = p_transaction_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'الحركة الأصلية غير موجودة';
    END IF;

    IF v_original.status <> 'active' THEN
        RAISE EXCEPTION 'لا يمكن تعديل حركة غير نشطة أو سبق تعديلها';
    END IF;

    IF EXISTS (SELECT 1 FROM public.settlement_payments sp WHERE sp.transaction_id = p_transaction_id) OR EXISTS (SELECT 1 FROM public.project_closure_payments cp WHERE cp.transaction_id = p_transaction_id) THEN
        RAISE EXCEPTION 'لا يمكن تعديل حركة صرف مرتبطة بتسوية؛ استخدم إجراء عكس الصرف المخصص';
    END IF;

    v_reversal_entry_id :=
        public.reverse_transaction_journal(
            p_transaction_id,
            trim(p_reason)
        );

    UPDATE public.transactions
    SET status = 'superseded'
    WHERE id = p_transaction_id AND status = 'active';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'تعذر تحديث حالة الحركة الأصلية';
    END IF;

    v_replacement_id :=
        public.record_and_post_transaction(
            p_transaction_type,
            p_amount,
            p_transaction_date,
            p_description,
            p_project_id,
            p_person_id,
            p_from_account_id,
            p_to_account_id,
            p_request_id
        );

    UPDATE public.transactions SET replaced_by_transaction_id = v_replacement_id WHERE id = p_transaction_id AND status = 'superseded';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'تعذر تحديث حالة الحركة الأصلية';
    END IF;

    SELECT *
    INTO v_replacement
    FROM public.transactions
    WHERE id = v_replacement_id;

    INSERT INTO public.transaction_audit_log (
        transaction_id,
        action,
        old_data,
        new_data,
        reason,
        performed_by
    )
    VALUES (
        p_transaction_id,
        'edited',
        to_jsonb(v_original),
        jsonb_build_object(
            'status', 'superseded',
            'reversal_journal_entry_id', v_reversal_entry_id,
            'replacement_transaction_id', v_replacement_id,
            'request_id', p_request_id,
            'replacement_transaction', to_jsonb(v_replacement)
        ),
        trim(p_reason),
        auth.uid()
    );

    RETURN v_replacement_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.get_party_loss_balance(p_project_id uuid, p_party_type text, p_person_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(total_losses numeric, total_recovered numeric, remaining_loss numeric)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
  WITH losses AS (
    SELECT COALESCE(SUM(l.amount),0) AS total
    FROM public.party_loss_ledger l
    JOIN public.project_settlements s ON s.id=l.settlement_id
    WHERE l.project_id=p_project_id
      AND l.party_type=p_party_type
      AND l.person_id IS NOT DISTINCT FROM p_person_id
      AND l.entry_type='loss_created'
      AND s.status='approved'
  ),
  recoveries AS (
    SELECT COALESCE(SUM(link.amount),0) AS total
    FROM public.party_loss_recovery_links link
    JOIN public.party_loss_ledger recovery ON recovery.id=link.recovery_entry_id
    JOIN public.project_settlements recovery_settlement ON recovery_settlement.id=recovery.settlement_id
    JOIN public.party_loss_ledger original ON original.id=link.original_loss_entry_id
    JOIN public.project_settlements original_settlement ON original_settlement.id=original.settlement_id
    WHERE original.project_id=p_project_id
      AND original.party_type=p_party_type
      AND original.person_id IS NOT DISTINCT FROM p_person_id
      AND original.entry_type='loss_created'
      AND recovery.entry_type='loss_recovered'
      AND recovery_settlement.status='approved'
      AND original_settlement.status='approved'
  )
  SELECT losses.total,recoveries.total,GREATEST(losses.total-recoveries.total,0)
  FROM losses,recoveries;
$function$
;

CREATE OR REPLACE FUNCTION public.get_party_opening_loss(p_project_id uuid, p_party_type text, p_person_id uuid, p_period_start date)
 RETURNS numeric
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
    SELECT GREATEST(
        COALESCE((
            SELECT SUM(l.amount)
            FROM public.party_loss_ledger l
            JOIN public.project_settlements s
              ON s.id = l.settlement_id
            WHERE l.project_id = p_project_id
              AND l.party_type = p_party_type
              AND l.person_id IS NOT DISTINCT FROM p_person_id
              AND l.entry_type = 'loss_created'
              AND s.status = 'approved'
              AND s.period_end < p_period_start
        ), 0)
        -
        COALESCE((
            SELECT SUM(link.amount)
            FROM public.party_loss_recovery_links link
            JOIN public.party_loss_ledger recovery
              ON recovery.id = link.recovery_entry_id
            JOIN public.project_settlements s
              ON s.id = recovery.settlement_id
            WHERE recovery.project_id = p_project_id
              AND recovery.party_type = p_party_type
              AND recovery.person_id IS NOT DISTINCT FROM p_person_id
              AND recovery.entry_type = 'loss_recovered'
              AND s.status = 'approved'
              AND s.period_end < p_period_start
        ), 0),
        0
    );
$function$
;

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

CREATE OR REPLACE FUNCTION public.prevent_overlapping_project_settlements()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.period_start IS NULL OR NEW.period_end IS NULL OR NEW.period_end < NEW.period_start THEN
        RAISE EXCEPTION 'فترة التسوية غير صحيحة';
    END IF;

    IF NEW.status <> 'reversed' THEN
        PERFORM pg_advisory_xact_lock(hashtextextended(NEW.project_id::text, 0));

        IF EXISTS (
            SELECT 1
            FROM public.project_settlements existing
            WHERE existing.project_id = NEW.project_id
              AND existing.id IS DISTINCT FROM NEW.id
              AND existing.status <> 'reversed'
              AND daterange(existing.period_start, existing.period_end, '[]')
                  && daterange(NEW.period_start, NEW.period_end, '[]')
        ) THEN
            RAISE EXCEPTION 'توجد تسوية أخرى تتداخل مع هذه الفترة للمشروع';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.prevent_unsettled_unit_reservation_transition()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare v_deposited numeric(18,2); v_refunded numeric(18,2); v_applied numeric(18,2);
begin
 if old.status='active' and new.status='cancelled' then
   select coalesce((select sum(d.amount) from public.unit_reservation_deposits d where d.reservation_id=old.id),0),
          coalesce((select sum(r.amount) from public.unit_reservation_deposit_refunds r join public.unit_reservation_deposits d on d.id=r.deposit_id where d.reservation_id=old.id),0)
   into v_deposited,v_refunded;
   if v_refunded < v_deposited then raise exception 'لا يمكن إلغاء الحجز قبل رد كامل العربون المحصل. المحصل: %، المردود: %',v_deposited,v_refunded; end if;
 end if;
 if old.status='active' and new.status='converted' then
   select coalesce((select sum(d.amount) from public.unit_reservation_deposits d where d.reservation_id=old.id),0),
          coalesce((select sum(r.amount) from public.unit_reservation_deposit_refunds r join public.unit_reservation_deposits d on d.id=r.deposit_id where d.reservation_id=old.id),0),
          coalesce((select sum(a.amount) from public.unit_reservation_deposit_applications a join public.unit_reservation_deposits d on d.id=a.deposit_id where d.reservation_id=old.id),0)
   into v_deposited,v_refunded,v_applied;
   if v_applied <> v_deposited-v_refunded then
     raise exception 'لا يمكن تحويل الحجز إلى بيع قبل ترحيل صافي العربون بالكامل على عقد البيع. الصافي: %، المرحل: %',v_deposited-v_refunded,v_applied;
   end if;
 end if;
 return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_account_identity_after_posting()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF (
        NEW.account_type IS DISTINCT FROM OLD.account_type
        OR NEW.project_id IS DISTINCT FROM OLD.project_id
        OR NEW.owner_person_id IS DISTINCT FROM OLD.owner_person_id
        OR NEW.currency IS DISTINCT FROM OLD.currency
    ) AND EXISTS (
        SELECT 1
        FROM public.journal_lines jl
        WHERE jl.account_id = OLD.id
    ) THEN
        RAISE EXCEPTION 'لا يمكن تغيير نوع الحساب أو ربطه بعد استخدامه في قيود يومية؛ أنشئ حسابًا جديدًا بدلًا من ذلك';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_approved_loss_recovery_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    related_ids uuid[];
    linked_settlement_id uuid;
    settlement_status text;
BEGIN
    IF TG_OP = 'INSERT' THEN
        related_ids := ARRAY[NEW.recovery_entry_id];
    ELSIF TG_OP = 'UPDATE' THEN
        related_ids := ARRAY[
            OLD.recovery_entry_id,
            NEW.recovery_entry_id
        ];
    ELSE
        related_ids := ARRAY[OLD.recovery_entry_id];
    END IF;

    FOR linked_settlement_id IN
        SELECT DISTINCT settlement_id
        FROM public.party_loss_ledger
        WHERE id = ANY(related_ids)
    LOOP
        SELECT status
        INTO settlement_status
        FROM public.project_settlements
        WHERE id = linked_settlement_id;

        IF settlement_status IN ('approved', 'reversed') THEN
            RAISE EXCEPTION
                'Cannot change recovery links of a finalized settlement';
        END IF;
    END LOOP;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_linked_loss_ledger()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.party_loss_recovery_links
        WHERE recovery_entry_id = OLD.id
           OR original_loss_entry_id = OLD.id
    ) THEN
        RAISE EXCEPTION
            'Cannot modify or delete a loss entry linked to a recovery';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_posted_journal_entry()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF OLD.status = 'posted' THEN
        RAISE EXCEPTION 'Posted journal entries cannot be changed or deleted';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    IF NEW.status NOT IN ('draft', 'posted') THEN
        RAISE EXCEPTION 'Invalid journal entry status transition';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_posted_journal_lines()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_entry_id uuid;
    v_status text;
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_entry_id := OLD.journal_entry_id;
    ELSE
        v_entry_id := NEW.journal_entry_id;
    END IF;

    SELECT status INTO v_status
    FROM public.journal_entries
    WHERE id = v_entry_id;

    IF v_status = 'posted' THEN
        RAISE EXCEPTION 'Lines of posted entries cannot be changed';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_user_profile_role()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.role IS DISTINCT FROM OLD.role
       AND public.current_user_role() IS DISTINCT FROM 'owner'
    THEN
        RAISE EXCEPTION 'Only owner can change user roles';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.record_and_post_transaction(p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_transaction_id uuid;
    v_entry_id uuid;
    v_from public.accounts%ROWTYPE;
    v_to public.accounts%ROWTYPE;
    v_project_status text;
    v_available_balance numeric;
    v_person_available_capital numeric;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مصرح لك بتسجيل الحركات المالية';
    END IF;

    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'المبلغ يجب أن يكون أكبر من صفر';
    END IF;

    IF p_transaction_type NOT IN (
        'income', 'expense', 'transfer', 'investment', 'withdrawal'
    ) THEN
        RAISE EXCEPTION 'نوع الحركة غير مدعوم';
    END IF;
    IF p_project_id IS NOT NULL THEN
        SELECT status INTO v_project_status FROM public.projects WHERE id = p_project_id;
        IF NOT FOUND OR v_project_status <> 'active' THEN
            RAISE EXCEPTION 'لا يمكن تسجيل حركة جديدة على مشروع غير نشط أو مكتمل';
        END IF;
    END IF;

    IF p_from_account_id IS NULL OR p_to_account_id IS NULL
       OR p_from_account_id = p_to_account_id THEN
        RAISE EXCEPTION 'يجب اختيار حسابين مختلفين';
    END IF;

    PERFORM a.id
    FROM public.accounts a
    WHERE a.id IN (p_from_account_id, p_to_account_id)
    ORDER BY a.id
    FOR UPDATE;

    SELECT * INTO v_from
    FROM public.accounts
    WHERE id = p_from_account_id AND is_active = true;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'حساب المصدر غير موجود أو غير نشط';
    END IF;

    SELECT * INTO v_to
    FROM public.accounts
    WHERE id = p_to_account_id AND is_active = true;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'حساب الوجهة غير موجود أو غير نشط';
    END IF;

    IF v_from.currency IS DISTINCT FROM v_to.currency THEN
        RAISE EXCEPTION 'لا يمكن تسجيل حركة بين حسابين بعملتين مختلفتين';
    END IF;
    IF v_from.currency <> 'EGP' OR v_to.currency <> 'EGP' THEN
        RAISE EXCEPTION 'النظام يدعم حاليًا تسجيل الحركات بالجنيه المصري فقط حتى إضافة معالجة فروق العملة';
    END IF;

    IF p_transaction_type IN ('investment', 'withdrawal') THEN
        IF p_project_id IS NULL OR p_person_id IS NULL THEN
            RAISE EXCEPTION 'الاستثمار والسحب يحتاجان مشروعًا ومستثمرًا';
        END IF;

        SELECT status INTO v_project_status
        FROM public.projects
        WHERE id = p_project_id;

        IF NOT FOUND OR v_project_status <> 'active' THEN
            RAISE EXCEPTION 'المشروع غير موجود أو غير نشط';
        END IF;

        IF p_transaction_type = 'investment' THEN
            IF v_from.account_type <> 'investor_funds'
               OR v_from.owner_person_id IS DISTINCT FROM p_person_id
               OR v_to.account_type <> 'project_funds'
               OR v_to.project_id IS DISTINCT FROM p_project_id
            THEN
                RAISE EXCEPTION 'حسابات الاستثمار غير صحيحة';
            END IF;
        ELSE
            IF v_from.account_type <> 'project_funds'
               OR v_from.project_id IS DISTINCT FROM p_project_id
               OR v_to.account_type <> 'investor_funds'
               OR v_to.owner_person_id IS DISTINCT FROM p_person_id
            THEN
                RAISE EXCEPTION 'حسابات السحب غير صحيحة';
            END IF;

            SELECT
                v_from.opening_balance +
                COALESCE(SUM(jl.debit - jl.credit), 0)
            INTO v_available_balance
            FROM public.journal_lines jl
            JOIN public.journal_entries je
                ON je.id = jl.journal_entry_id
            WHERE jl.account_id = v_from.id
              AND je.status = 'posted';

            PERFORM pg_advisory_xact_lock(hashtextextended('investor-capital:' || p_project_id::text || ':' || p_person_id::text, 0));
            SELECT COALESCE(SUM(CASE WHEN t.transaction_type = 'investment' THEN t.amount WHEN t.transaction_type = 'withdrawal' THEN -t.amount ELSE 0 END), 0)
            INTO v_person_available_capital
            FROM public.transactions t
            WHERE t.project_id = p_project_id
              AND t.person_id = p_person_id
              AND t.status = 'active'
              AND t.transaction_type IN ('investment', 'withdrawal');
            IF v_person_available_capital < p_amount THEN
                RAISE EXCEPTION 'رصيد رأس مال المستثمر غير كافٍ. المتاح: %، المطلوب: %', v_person_available_capital, p_amount;
            END IF;
            IF v_available_balance < p_amount THEN
                RAISE EXCEPTION
                    'رصيد المشروع غير كافٍ. المتاح: %، المطلوب: %',
                    v_available_balance, p_amount;
            END IF;
        END IF;

    ELSIF p_transaction_type = 'income' THEN
        IF p_project_id IS NULL
           OR v_from.account_type <> 'revenue'
           OR v_from.project_id IS DISTINCT FROM p_project_id
           OR v_to.account_type NOT IN ('cash', 'bank')
           OR (v_to.project_id IS NOT NULL AND v_to.project_id <> p_project_id)
        THEN
            RAISE EXCEPTION 'حسابات الدخل غير صحيحة';
        END IF;

    ELSIF p_transaction_type = 'expense' THEN
        IF p_project_id IS NULL
           OR v_from.account_type NOT IN ('cash', 'bank')
           OR (v_from.project_id IS NOT NULL AND v_from.project_id <> p_project_id)
           OR v_to.account_type <> 'expense'
           OR v_to.project_id IS DISTINCT FROM p_project_id
        THEN
            RAISE EXCEPTION 'حسابات المصروف غير صحيحة';
        END IF;
        IF v_from.currency <> v_to.currency OR v_from.normal_balance <> 'debit' THEN
            RAISE EXCEPTION 'عملة أو طبيعة حساب الدفع غير صحيحة';
        END IF;
        SELECT v_from.opening_balance + COALESCE(SUM(jl.debit - jl.credit), 0)
        INTO v_available_balance FROM public.journal_lines jl
        JOIN public.journal_entries je ON je.id = jl.journal_entry_id
        WHERE jl.account_id = v_from.id AND je.status = 'posted';
        IF v_available_balance < p_amount THEN
            RAISE EXCEPTION 'رصيد حساب الدفع غير كافٍ. المتاح: %، المطلوب: %', v_available_balance, p_amount;
        END IF;

    ELSIF p_transaction_type = 'transfer' THEN
        IF v_from.account_type NOT IN ('cash', 'bank', 'project_funds')
           OR v_to.account_type NOT IN ('cash', 'bank', 'project_funds')
           OR (v_from.account_type = 'project_funds' AND v_to.account_type = 'project_funds')
        THEN
            RAISE EXCEPTION 'التحويل متاح بين الخزينة والبنك وأموال المشروع';
        END IF;
        IF (v_from.account_type = 'project_funds' AND v_from.project_id IS NULL)
           OR (v_to.account_type = 'project_funds' AND v_to.project_id IS NULL) THEN
            RAISE EXCEPTION 'حساب أموال المشروع يجب أن يكون مرتبطًا بمشروع';
        END IF;
        IF v_from.project_id IS NOT NULL AND v_to.project_id IS NOT NULL AND v_from.project_id <> v_to.project_id THEN
            RAISE EXCEPTION 'لا يمكن التحويل مباشرة بين حسابات مشروعين مختلفين';
        END IF;
        IF p_project_id IS DISTINCT FROM COALESCE(v_from.project_id, v_to.project_id) THEN
            RAISE EXCEPTION 'المشروع المحدد لا يطابق نطاق حسابات التحويل';
        END IF;
        IF v_from.normal_balance <> 'debit' OR v_to.normal_balance <> 'debit' THEN
            RAISE EXCEPTION 'طبيعة حسابات التحويل غير صحيحة';
        END IF;
        SELECT v_from.opening_balance + COALESCE(SUM(jl.debit - jl.credit), 0)
        INTO v_available_balance FROM public.journal_lines jl
        JOIN public.journal_entries je ON je.id = jl.journal_entry_id
        WHERE jl.account_id = v_from.id AND je.status = 'posted';
        IF v_available_balance < p_amount THEN
            RAISE EXCEPTION 'رصيد حساب المصدر غير كافٍ للتحويل. المتاح: %، المطلوب: %', v_available_balance, p_amount;
        END IF;
    END IF;

    INSERT INTO public.transactions (
        transaction_type, amount, transaction_date,
        description, project_id, person_id,
        from_account_id, to_account_id
    )
    VALUES (
        p_transaction_type, p_amount,
        COALESCE(p_transaction_date, now()),
        p_description, p_project_id, p_person_id,
        p_from_account_id, p_to_account_id
    )
    RETURNING id INTO v_transaction_id;

    INSERT INTO public.journal_entries (
        entry_date, description, status, transaction_id
    )
    VALUES (
        COALESCE(p_transaction_date, now()),
        p_description, 'draft', v_transaction_id
    )
    RETURNING id INTO v_entry_id;

    INSERT INTO public.journal_lines (
        journal_entry_id, account_id, debit, credit, description
    )
    VALUES
        (v_entry_id, v_to.id, p_amount, 0, p_description),
        (v_entry_id, v_from.id, 0, p_amount, p_description);

    UPDATE public.journal_entries
    SET status = 'posted'
    WHERE id = v_entry_id AND status = 'draft';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'فشل ترحيل قيد اليومية';
    END IF;

    RETURN v_transaction_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.record_and_post_transaction(p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_existing public.transactions%ROWTYPE;
    v_transaction_id uuid;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
    END IF;

    IF COALESCE(public.current_user_role(), '') NOT IN ('owner', 'operator') THEN
        RAISE EXCEPTION 'غير مصرح لك بتسجيل الحركات المالية';
    END IF;

    IF p_request_id IS NULL THEN
        RAISE EXCEPTION 'رقم الطلب مطلوب لمنع تكرار الحركة';
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended(p_request_id::text, 0)
    );

    SELECT * INTO v_existing
    FROM public.transactions
    WHERE request_id = p_request_id;

    IF FOUND THEN
        IF v_existing.transaction_type IS DISTINCT FROM p_transaction_type
           OR v_existing.amount IS DISTINCT FROM p_amount
           OR v_existing.description IS DISTINCT FROM p_description
           OR v_existing.project_id IS DISTINCT FROM p_project_id
           OR v_existing.person_id IS DISTINCT FROM p_person_id
           OR v_existing.from_account_id IS DISTINCT FROM p_from_account_id
           OR v_existing.to_account_id IS DISTINCT FROM p_to_account_id
           OR (
               p_transaction_date IS NOT NULL
               AND v_existing.transaction_date IS DISTINCT FROM p_transaction_date
           )
        THEN
            RAISE EXCEPTION 'رقم الطلب مستخدم لحركة مختلفة';
        END IF;

        RETURN v_existing.id;
    END IF;

    v_transaction_id := public.record_and_post_transaction(
        p_transaction_type,
        p_amount,
        p_transaction_date,
        p_description,
        p_project_id,
        p_person_id,
        p_from_account_id,
        p_to_account_id
    );

    UPDATE public.transactions
    SET request_id = p_request_id
    WHERE id = v_transaction_id;

    RETURN v_transaction_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.record_investor_settlement_payment(p_allocation_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_existing public.settlement_payments%ROWTYPE;
  v_allocation public.settlement_allocations%ROWTYPE;
  v_settlement public.project_settlements%ROWTYPE;
  v_cash public.accounts%ROWTYPE;
  v_payable_account_id uuid;
  v_payable_available numeric(18,2);
  v_transaction_id uuid;
  v_entry_id uuid;
  v_payment_id uuid;
  v_paid numeric(18,2);
  v_outstanding numeric(18,2);
  v_available numeric(18,2);
  v_description text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
  END IF;
  IF COALESCE(public.current_user_role(), '') <> 'owner' THEN
    RAISE EXCEPTION 'صرف مستحقات المستثمرين يحتاج صلاحية المالك';
  END IF;
  IF p_request_id IS NULL THEN
    RAISE EXCEPTION 'رقم طلب الدفع مطلوب لمنع تكرار الصرف';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'مبلغ الصرف يجب أن يكون أكبر من صفر';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('settlement-payment:' || p_request_id::text, 0));

  SELECT * INTO v_existing
  FROM public.settlement_payments
  WHERE request_id = p_request_id;
  IF FOUND THEN
    IF v_existing.allocation_id IS DISTINCT FROM p_allocation_id
       OR v_existing.account_id IS DISTINCT FROM p_account_id
       OR v_existing.amount IS DISTINCT FROM p_amount
       OR v_existing.payment_type IS DISTINCT FROM 'profit_payout'
    THEN
      RAISE EXCEPTION 'رقم طلب الدفع مستخدم لعملية مختلفة';
    END IF;
    RETURN v_existing.id;
  END IF;

  SELECT * INTO v_allocation
  FROM public.settlement_allocations
  WHERE id = p_allocation_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'توزيع الاستحقاق غير موجود';
  END IF;
  IF v_allocation.party_type <> 'investor' OR v_allocation.person_id IS NULL THEN
    RAISE EXCEPTION 'لا يمكن صرف استحقاق المالك من التسويات الدورية';
  END IF;

  SELECT * INTO v_settlement
  FROM public.project_settlements
  WHERE id = v_allocation.settlement_id
  FOR UPDATE;
  IF NOT FOUND OR v_settlement.status <> 'approved' THEN
    RAISE EXCEPTION 'يجب اعتماد التسوية قبل صرف مستحقات المستثمر';
  END IF;

  SELECT COALESCE(SUM(amount), 0)
  INTO v_paid
  FROM public.settlement_payments
  WHERE allocation_id = p_allocation_id
    AND payment_type = 'profit_payout' AND status = 'completed';

  v_outstanding := GREATEST(v_allocation.net_payable - v_paid, 0);
  IF p_amount > v_outstanding THEN
    RAISE EXCEPTION 'مبلغ الصرف يتجاوز المتبقي للمستثمر. المتبقي: %', v_outstanding;
  END IF;

  SELECT * INTO v_cash
  FROM public.accounts
  WHERE id = p_account_id
  FOR UPDATE;
  IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN ('cash', 'bank') OR (v_cash.account_name ILIKE '%test%' OR v_cash.account_name ILIKE '%تجريب%') THEN
    RAISE EXCEPTION 'اختر خزينة أو حسابًا بنكيًا نشطًا';
  END IF;
  IF v_cash.currency <> 'EGP' THEN
    RAISE EXCEPTION 'صرف التسويات متاح حاليًا لحسابات الجنيه المصري فقط';
  END IF;
  IF v_cash.project_id IS NOT NULL AND v_cash.project_id <> v_settlement.project_id THEN
    RAISE EXCEPTION 'حساب الصرف مرتبط بمشروع آخر';
  END IF;
  IF v_cash.normal_balance <> 'debit' THEN
    RAISE EXCEPTION 'طبيعة حساب الصرف غير صحيحة';
  END IF;

  SELECT v_cash.opening_balance + COALESCE(SUM(jl.debit - jl.credit), 0)
  INTO v_available
  FROM public.journal_lines jl
  JOIN public.journal_entries je ON je.id = jl.journal_entry_id
  WHERE jl.account_id = v_cash.id
    AND je.status = 'posted';
  IF v_available < p_amount THEN
    RAISE EXCEPTION 'رصيد الحساب غير كافٍ. المتاح: %، المطلوب: %', v_available, p_amount;
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('investor-profit-accrual:' || v_settlement.project_id::text, 0));
  SELECT id INTO v_payable_account_id
  FROM public.accounts
  WHERE account_type='liability'
    AND project_id=v_settlement.project_id
    AND account_category='investor_profit_payable'
    AND currency='EGP' AND normal_balance='credit'
    AND is_active=true
  ORDER BY created_at
  LIMIT 1
  FOR UPDATE;

  IF v_payable_account_id IS NULL THEN
    RAISE EXCEPTION 'لا يوجد حساب التزام معتمد لأرباح المستثمرين؛ تأكد من اعتماد التسوية محاسبيًا';
  END IF;

  SELECT a.opening_balance+COALESCE(SUM(jl.credit-jl.debit),0)
  INTO v_payable_available
  FROM public.accounts a
  LEFT JOIN public.journal_lines jl ON jl.account_id=a.id
  LEFT JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
  WHERE a.id=v_payable_account_id
  GROUP BY a.id,a.opening_balance;

  IF v_payable_available IS NULL OR v_payable_available<p_amount THEN
    RAISE EXCEPTION 'رصيد التزام أرباح المستثمرين غير كافٍ. المتاح: %، المطلوب: %',COALESCE(v_payable_available,0),p_amount;
  END IF;

  v_description := 'صرف أرباح مستحقة للمستثمر - التسوية ' || v_settlement.period_start::text || ' إلى ' || v_settlement.period_end::text;
  INSERT INTO public.transactions (
    transaction_type, amount, transaction_date, description, project_id, person_id, from_account_id, to_account_id
  )
  VALUES (
    'profit', p_amount, COALESCE(p_payment_date, now()), v_description,
    v_settlement.project_id, v_allocation.person_id, v_cash.id, v_payable_account_id
  )
  RETURNING id INTO v_transaction_id;

  INSERT INTO public.journal_entries (entry_date, description, status, transaction_id)
  VALUES (COALESCE(p_payment_date, now()), v_description, 'draft', v_transaction_id)
  RETURNING id INTO v_entry_id;

  INSERT INTO public.journal_lines (journal_entry_id, account_id, debit, credit, description)
  VALUES
    (v_entry_id, v_payable_account_id, p_amount, 0, 'تخفيض التزام أرباح مستحقة للمستثمر'),
    (v_entry_id, v_cash.id, 0, p_amount, 'صرف نقدي للمستثمر');

  PERFORM public.post_journal_entry(v_entry_id);

  INSERT INTO public.settlement_payments (
    allocation_id, account_id, payment_type, amount, payment_date,
    reference_number, notes, transaction_id, journal_entry_id, request_id
  )
  VALUES (
    p_allocation_id, p_account_id, 'profit_payout', p_amount, COALESCE(p_payment_date, now()),
    NULLIF(btrim(p_reference_number), ''), NULLIF(btrim(p_notes), ''),
    v_transaction_id, v_entry_id, p_request_id
  )
  RETURNING id INTO v_payment_id;

  INSERT INTO public.transaction_audit_log (
    transaction_id, action, old_data, new_data, reason, performed_by
  ) VALUES (
    v_transaction_id, 'settlement_payment_created', '{}'::jsonb,
    jsonb_build_object('payment_id', v_payment_id, 'amount', p_amount, 'account_id', p_account_id, 'journal_entry_id', v_entry_id),
    'صرف أرباح مستحقة للمستثمر من تسوية معتمدة', auth.uid()
  );

  RETURN v_payment_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.record_project_cost(p_project_id uuid, p_cost_type text, p_amount numeric, p_cost_date timestamp with time zone, p_description text, p_account_id uuid, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_account public.accounts%rowtype;
 v_expense_account_id uuid;
 v_existing public.project_cost_entries%rowtype;
 v_transaction_id uuid;
 v_cost_id uuid;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل تكاليف المشروعات'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ التكلفة ورقم الطلب مطلوبان'; end if;
 if p_cost_type not in ('land','construction','engineering','permits','utilities','marketing','other') then raise exception 'نوع التكلفة غير صحيح'; end if;
 if nullif(btrim(p_description),'') is null then raise exception 'وصف التكلفة مطلوب'; end if;
 perform pg_advisory_xact_lock(hashtextextended('project-cost:'||p_request_id::text,0));
 select * into v_existing from public.project_cost_entries where request_id=p_request_id;
 if found then
  if v_existing.project_id is distinct from p_project_id or v_existing.cost_type is distinct from p_cost_type or v_existing.amount is distinct from p_amount or v_existing.account_id is distinct from p_account_id then raise exception 'رقم الطلب مستخدم لتكلفة مختلفة'; end if;
  return v_existing.id;
 end if;
 select * into v_account from public.accounts where id=p_account_id for update;
 if not found or not v_account.is_active or v_account.account_type not in ('cash','bank') or v_account.currency<>'EGP' then raise exception 'اختر خزينة أو حسابًا بنكيًا نشطًا بالجنيه المصري'; end if;
 if v_account.project_id is not null and v_account.project_id<>p_project_id then raise exception 'حساب الصرف مرتبط بمشروع آخر'; end if;
 select id into v_expense_account_id from public.accounts
 where project_id=p_project_id and account_type='expense' and currency='EGP' and is_active
 and account_name not ilike '%test%' and account_name not ilike '%تجريب%'
 order by created_at limit 1 for update;
 if v_expense_account_id is null then raise exception 'لا يوجد حساب مصروفات نشط لهذا المشروع. أضف حساب مصروفات من قسم الحسابات أولًا'; end if;
 v_transaction_id:=public.record_and_post_transaction('expense',p_amount,coalesce(p_cost_date,now()),p_description,p_project_id,null,p_account_id,v_expense_account_id,p_request_id);
 insert into public.project_cost_entries(project_id,cost_type,amount,cost_date,description,account_id,transaction_id,request_id)
 values(p_project_id,p_cost_type,p_amount,coalesce(p_cost_date,now()),p_description,p_account_id,v_transaction_id,p_request_id)
 returning id into v_cost_id;
 return v_cost_id;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.record_project_owner_closure_payment(p_closure_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
 v_closure public.project_closures%ROWTYPE;
 v_cash public.accounts%ROWTYPE;
 v_existing public.project_closure_payments%ROWTYPE;
 v_distribution_account uuid;
 v_transaction uuid;
 v_entry uuid;
 v_payment uuid;
 v_paid numeric(18,2);
 v_available numeric(18,2);
 v_payable_available numeric(18,2);
 v_due numeric(18,2);
 v_description text;
BEGIN
 IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN
  RAISE EXCEPTION 'صرف مستحقات الوالد بعد إقفال المشروع متاح للمالك فقط';
 END IF;
 IF p_request_id IS NULL OR p_amount IS NULL OR p_amount<=0 THEN RAISE EXCEPTION 'مبلغ الصرف ورقم الطلب مطلوبان'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('owner-closure-payment:'||p_request_id::text,0));
 SELECT * INTO v_existing FROM public.project_closure_payments WHERE request_id=p_request_id;
 IF FOUND THEN
  IF v_existing.closure_id IS DISTINCT FROM p_closure_id OR v_existing.account_id IS DISTINCT FROM p_account_id OR v_existing.amount IS DISTINCT FROM p_amount THEN
   RAISE EXCEPTION 'رقم طلب الصرف مستخدم لعملية مختلفة';
  END IF;
  RETURN v_existing.id;
 END IF;
 SELECT * INTO v_closure FROM public.project_closures WHERE id=p_closure_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'سجل إقفال المشروع غير موجود'; END IF;
 SELECT COALESCE(SUM(amount),0) INTO v_paid FROM public.project_closure_payments WHERE closure_id=p_closure_id AND status='completed';
 v_due:=GREATEST(v_closure.owner_profit_due-v_paid,0);
 IF p_amount>v_due THEN RAISE EXCEPTION 'مبلغ الصرف يتجاوز مستحق الوالد المتبقي. المتبقي: %',v_due; END IF;
 SELECT * INTO v_cash FROM public.accounts WHERE id=p_account_id FOR UPDATE;
 IF NOT FOUND OR NOT v_cash.is_active OR v_cash.account_type NOT IN ('cash','bank') OR (v_cash.account_name ILIKE '%test%' OR v_cash.account_name ILIKE '%تجريب%') THEN RAISE EXCEPTION 'اختر خزينة أو حسابًا بنكيًا نشطًا'; END IF;
 IF v_cash.currency<>'EGP' OR v_cash.normal_balance<>'debit' THEN RAISE EXCEPTION 'حساب الصرف يجب أن يكون بالجنيه المصري وطبيعته مدينة'; END IF;
 IF v_cash.project_id IS DISTINCT FROM v_closure.project_id THEN RAISE EXCEPTION 'حساب الصرف مرتبط بمشروع آخر'; END IF;
 SELECT v_cash.opening_balance+COALESCE(SUM(jl.debit-jl.credit),0) INTO v_available
 FROM public.journal_lines jl JOIN public.journal_entries je ON je.id=jl.journal_entry_id
 WHERE jl.account_id=v_cash.id AND je.status='posted';
 IF v_available<p_amount THEN RAISE EXCEPTION 'رصيد الحساب غير كافٍ. المتاح: %، المطلوب: %',v_available,p_amount; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('owner-closure-profit:'||v_closure.project_id::text,0));
 SELECT id INTO v_distribution_account FROM public.accounts
 WHERE project_id=v_closure.project_id AND account_type='liability'
   AND account_category='owner_profit_payable' AND currency='EGP' AND normal_balance='credit' AND is_active ORDER BY created_at LIMIT 1 FOR UPDATE;
 IF v_distribution_account IS NULL THEN
  RAISE EXCEPTION 'لا يوجد حساب التزام معتمد لمستحقات المالك؛ أعد مراجعة إقفال المشروع';
 END IF;
 SELECT a.opening_balance+COALESCE(SUM(jl.credit-jl.debit),0) INTO v_payable_available
 FROM public.accounts a
 LEFT JOIN public.journal_lines jl ON jl.account_id=a.id
 LEFT JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.status='posted'
 WHERE a.id=v_distribution_account
 GROUP BY a.id,a.opening_balance;
 IF v_payable_available IS NULL OR v_payable_available<p_amount THEN
  RAISE EXCEPTION 'رصيد التزام مستحقات المالك غير كافٍ. المتاح: %، المطلوب: %',COALESCE(v_payable_available,0),p_amount;
 END IF;
 v_description:='صرف مستحقات المالك بعد إقفال المشروع - '||v_closure.closing_date::text;
 INSERT INTO public.transactions(transaction_type,amount,transaction_date,description,project_id,from_account_id,to_account_id)
 VALUES('profit',p_amount,COALESCE(p_payment_date,now()),v_description,v_closure.project_id,v_cash.id,v_distribution_account)
 RETURNING id INTO v_transaction;
 INSERT INTO public.journal_entries(entry_date,description,status,transaction_id)
 VALUES(COALESCE(p_payment_date,now()),v_description,'draft',v_transaction) RETURNING id INTO v_entry;
 INSERT INTO public.journal_lines(journal_entry_id,account_id,debit,credit,description)
 VALUES(v_entry,v_distribution_account,p_amount,0,'تخفيض التزام مستحقات المالك'),
       (v_entry,v_cash.id,0,p_amount,'صرف مستحقات المالك من الخزينة');
 PERFORM public.post_journal_entry(v_entry);
 INSERT INTO public.project_closure_payments(closure_id,account_id,amount,payment_date,reference_number,notes,request_id,transaction_id,journal_entry_id)
 VALUES(p_closure_id,p_account_id,p_amount,COALESCE(p_payment_date,now()),NULLIF(btrim(p_reference_number),''),NULLIF(btrim(p_notes),''),p_request_id,v_transaction,v_entry)
 RETURNING id INTO v_payment;
 INSERT INTO public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by)
 VALUES(v_transaction,'owner_closure_profit_paid','{}'::jsonb,
  jsonb_build_object('closure_payment_id',v_payment,'amount',p_amount,'account_id',p_account_id,'journal_entry_id',v_entry),
  'صرف مستحقات المالك بعد إقفال المشروع',auth.uid());
 RETURN v_payment;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.record_unit_reservation_deposit(p_reservation_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_res public.unit_reservations%rowtype; v_unit public.project_units%rowtype; v_cash public.accounts%rowtype;
 v_liability public.accounts%rowtype; v_existing public.unit_reservation_deposits%rowtype;
 v_tx_id uuid; v_entry_id uuid; v_deposit_id uuid; v_collected numeric(18,2); v_description text;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل عربون الحجز'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ العربون ورقم الطلب مطلوبان ويجب أن يكون المبلغ أكبر من صفر'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-reservation-deposit:'||p_request_id::text,0));
 select * into v_existing from public.unit_reservation_deposits where request_id=p_request_id;
 if found then
  if v_existing.reservation_id is distinct from p_reservation_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لعربون مختلف'; end if;
  return v_existing.id;
 end if;
 if exists(select 1 from public.transactions where request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if;
 select * into v_res from public.unit_reservations where id=p_reservation_id for update;
 if not found or v_res.status<>'active' then raise exception 'الحجز غير موجود أو لم يعد نشطًا'; end if;
 select * into v_unit from public.project_units where id=v_res.unit_id;
 if not found then raise exception 'الوحدة المرتبطة بالحجز غير موجودة'; end if;
 select coalesce(sum(d.amount),0) into v_collected from public.unit_reservation_deposits d where d.reservation_id=p_reservation_id;
 if p_amount>greatest(v_res.deposit_agreed-v_collected,0) then raise exception 'مبلغ العربون يتجاوز المتبقي المتفق عليه: %',greatest(v_res.deposit_agreed-v_collected,0); end if;
 select * into v_cash from public.accounts where id=p_account_id for update;
 if not found or not v_cash.is_active or v_cash.account_type not in ('cash','bank') or v_cash.currency<>'EGP' or (v_cash.project_id is not null and v_cash.project_id<>v_unit.project_id) then raise exception 'اختر خزينة أو بنكًا نشطًا بالجنيه المصري وضمن نطاق المشروع'; end if;
 select * into v_liability from public.accounts where project_id=v_unit.project_id and account_type='liability' and normal_balance='credit' and account_category='unit_reservation_deposits' and currency='EGP' and is_active order by created_at limit 1 for update;
 if not found then raise exception 'أنشئ حساب التزامات مرتبطًا بالمشروع، وطبيعة الرصيد دائن، وفئة الحساب unit_reservation_deposits'; end if;
 v_description:='تحصيل عربون حجز وحدة '||v_unit.unit_code||' - '||v_res.customer_name;
 insert into public.transactions(transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,request_id)
 values('transfer',p_amount,coalesce(p_receipt_date,now()),v_description,v_unit.project_id,null,v_liability.id,v_cash.id,p_request_id) returning id into v_tx_id;
 insert into public.journal_entries(entry_date,description,status,transaction_id) values(coalesce(p_receipt_date,now()),v_description,'draft',v_tx_id) returning id into v_entry_id;
 insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description) values(v_entry_id,v_cash.id,p_amount,0,v_description),(v_entry_id,v_liability.id,0,p_amount,v_description);
 update public.journal_entries set status='posted' where id=v_entry_id and status='draft';
 if not found then raise exception 'فشل ترحيل قيد عربون الحجز'; end if;
 insert into public.unit_reservation_deposits(reservation_id,account_id,liability_account_id,amount,receipt_date,notes,request_id,transaction_id,created_by)
 values(p_reservation_id,v_cash.id,v_liability.id,p_amount,coalesce(p_receipt_date,now()),nullif(btrim(p_notes),''),p_request_id,v_tx_id,auth.uid()) returning id into v_deposit_id;
 return v_deposit_id;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.record_unit_reservation_deposit_refund(p_deposit_id uuid, p_account_id uuid, p_amount numeric, p_refund_date timestamp with time zone, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_deposit public.unit_reservation_deposits%rowtype;
 v_res public.unit_reservations%rowtype;
 v_unit public.project_units%rowtype;
 v_cash public.accounts%rowtype;
 v_liability public.accounts%rowtype;
 v_existing public.unit_reservation_deposit_refunds%rowtype;
 v_refunded numeric(18,2);
 v_liability_balance numeric(18,2);
 v_cash_balance numeric(18,2);
 v_tx_id uuid;
 v_entry_id uuid;
 v_refund_id uuid;
 v_description text;
 v_reservation_id uuid;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح برد عربون الحجز'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 or p_deposit_id is null or p_account_id is null then raise exception 'بيانات رد العربون غير مكتملة'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-reservation-deposit-refund:'||p_request_id::text,0));
 select * into v_existing from public.unit_reservation_deposit_refunds where request_id=p_request_id;
 if found then
  if v_existing.deposit_id is distinct from p_deposit_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لعملية رد مختلفة'; end if;
  return v_existing.id;
 end if;
 if exists(select 1 from public.transactions where request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if;
 select reservation_id into v_reservation_id from public.unit_reservation_deposits where id=p_deposit_id;
 if not found then raise exception 'إيصال العربون غير موجود'; end if;
 select * into v_res from public.unit_reservations where id=v_reservation_id for update;
 if not found or v_res.status='converted' then raise exception 'لا يمكن رد عربون حجز تم تحويله إلى عقد بيع'; end if;
 select * into v_deposit from public.unit_reservation_deposits where id=p_deposit_id for update;
 if not found then raise exception 'إيصال العربون غير موجود'; end if;
 select * into v_unit from public.project_units where id=v_res.unit_id;
 if not found then raise exception 'الوحدة غير موجودة'; end if;
 select coalesce(sum(r.amount),0) into v_refunded from public.unit_reservation_deposit_refunds r where r.deposit_id=p_deposit_id;
 if p_amount>greatest(v_deposit.amount-v_refunded,0) then raise exception 'مبلغ الرد يتجاوز المتبقي من هذا العربون: %',greatest(v_deposit.amount-v_refunded,0); end if;
 select * into v_cash from public.accounts where id=p_account_id for update;
 if not found or not v_cash.is_active or v_cash.account_type not in ('cash','bank') or v_cash.currency<>'EGP' or (v_cash.project_id is not null and v_cash.project_id<>v_unit.project_id) then raise exception 'اختر خزينة أو بنكًا نشطًا بالجنيه المصري وضمن نطاق المشروع'; end if;
 select * into v_liability from public.accounts where id=v_deposit.liability_account_id and is_active for update;
 if not found or v_liability.account_type<>'liability' or v_liability.normal_balance<>'credit' or v_liability.project_id is distinct from v_unit.project_id or v_liability.currency<>'EGP' then raise exception 'حساب التزام العربون غير صالح أو غير نشط'; end if;
 select v_liability.opening_balance+coalesce(sum(jl.credit-jl.debit),0) into v_liability_balance from public.journal_lines jl join public.journal_entries je on je.id=jl.journal_entry_id where jl.account_id=v_liability.id and je.status='posted';
 if v_liability_balance<p_amount then raise exception 'رصيد التزام العربون غير كافٍ للرد'; end if;
 select v_cash.opening_balance+coalesce(sum(jl.debit-jl.credit),0) into v_cash_balance from public.journal_lines jl join public.journal_entries je on je.id=jl.journal_entry_id where jl.account_id=v_cash.id and je.status='posted';
 if v_cash_balance<p_amount then raise exception 'رصيد الخزينة أو البنك غير كافٍ للرد'; end if;
 v_description:='رد عربون حجز وحدة '||v_unit.unit_code||' - '||v_res.customer_name;
 insert into public.transactions(transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,request_id)
 values('transfer',p_amount,coalesce(p_refund_date,now()),v_description,v_unit.project_id,null,v_cash.id,v_liability.id,p_request_id) returning id into v_tx_id;
 insert into public.journal_entries(entry_date,description,status,transaction_id) values(coalesce(p_refund_date,now()),v_description,'draft',v_tx_id) returning id into v_entry_id;
 insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description) values(v_entry_id,v_liability.id,p_amount,0,v_description),(v_entry_id,v_cash.id,0,p_amount,v_description);
 update public.journal_entries set status='posted' where id=v_entry_id and status='draft';
 if not found then raise exception 'فشل ترحيل قيد رد العربون'; end if;
 insert into public.unit_reservation_deposit_refunds(deposit_id,account_id,amount,refund_date,notes,request_id,transaction_id,created_by)
 values(p_deposit_id,p_account_id,p_amount,coalesce(p_refund_date,now()),nullif(btrim(p_notes),''),p_request_id,v_tx_id,auth.uid()) returning id into v_refund_id;
 return v_refund_id;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.record_unit_sale_receipt(p_sale_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_sale public.unit_sales%rowtype;
 v_unit public.project_units%rowtype;
 v_account public.accounts%rowtype;
 v_revenue_account_id uuid;
 v_existing public.unit_sale_receipts%rowtype;
 v_collected numeric(18,2);
 v_transaction_id uuid;
 v_receipt_id uuid;
 v_description text;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل تحصيلات بيع الوحدات'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ التحصيل ورقم الطلب مطلوبان'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-sale-receipt:'||p_request_id::text,0));
 select * into v_existing from public.unit_sale_receipts where request_id=p_request_id;
 if found then
  if v_existing.sale_id is distinct from p_sale_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لتحصيل مختلف'; end if;
  return v_existing.id;
 end if;
 select * into v_sale from public.unit_sales where id=p_sale_id and status='active' for update;
 if not found then raise exception 'عقد بيع الوحدة غير موجود أو ملغي'; end if;
 select * into v_unit from public.project_units where id=v_sale.unit_id;
 if not found then raise exception 'الوحدة المرتبطة بالعقد غير موجودة'; end if;
 select coalesce(sum(amount),0) into v_collected from public.unit_sale_receipts where sale_id=p_sale_id and status='completed';
 if p_amount>greatest(v_sale.sale_price-v_collected,0) then raise exception 'مبلغ التحصيل يتجاوز المتبقي على المشتري. المتبقي: %',greatest(v_sale.sale_price-v_collected,0); end if;
 select * into v_account from public.accounts where id=p_account_id for update;
 if not found or not v_account.is_active or v_account.account_type not in ('cash','bank') or v_account.currency<>'EGP' then raise exception 'اختر خزينة أو حسابًا بنكيًا نشطًا بالجنيه المصري'; end if;
 if v_account.project_id is not null and v_account.project_id<>v_unit.project_id then raise exception 'حساب التحصيل مرتبط بمشروع آخر'; end if;
 select id into v_revenue_account_id from public.accounts
 where project_id=v_unit.project_id and account_type='revenue' and currency='EGP' and is_active
 and account_name not ilike '%test%' and account_name not ilike '%تجريب%'
 order by created_at limit 1 for update;
 if v_revenue_account_id is null then raise exception 'لا يوجد حساب إيرادات نشط لهذا المشروع. أضف حساب إيرادات من قسم الحسابات أولًا'; end if;
 v_description:='تحصيل دفعة من بيع الوحدة '||v_unit.unit_code||' - '||v_sale.buyer_name;
 v_transaction_id:=public.record_and_post_transaction('income',p_amount,coalesce(p_receipt_date,now()),v_description,v_unit.project_id,null,v_revenue_account_id,p_account_id,p_request_id);
 insert into public.unit_sale_receipts(sale_id,account_id,amount,receipt_date,reference_number,notes,request_id,transaction_id)
 values(p_sale_id,p_account_id,p_amount,coalesce(p_receipt_date,now()),nullif(btrim(p_reference_number),''),nullif(btrim(p_notes),''),p_request_id,v_transaction_id)
 returning id into v_receipt_id;
 return v_receipt_id;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.reverse_investor_settlement_payment(p_payment_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_payment public.settlement_payments%ROWTYPE;
  v_transaction public.transactions%ROWTYPE;
  v_reversal_entry_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
  END IF;
  IF COALESCE(public.current_user_role(), '') <> 'owner' THEN
    RAISE EXCEPTION 'عكس صرف التسويات متاح للمالك فقط';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason)) < 3 THEN
    RAISE EXCEPTION 'يجب إدخال سبب واضح لعكس الصرف';
  END IF;

  SELECT * INTO v_payment
  FROM public.settlement_payments
  WHERE id = p_payment_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'سجل الصرف غير موجود';
  END IF;
  IF v_payment.status <> 'completed' THEN
    RAISE EXCEPTION 'عملية الصرف سبق عكسها';
  END IF;
  IF v_payment.payment_type <> 'profit_payout' THEN
    RAISE EXCEPTION 'نوع الصرف لا يدعم العكس من هذا الإجراء';
  END IF;

  SELECT * INTO v_transaction
  FROM public.transactions
  WHERE id = v_payment.transaction_id
  FOR UPDATE;
  IF NOT FOUND OR v_transaction.status <> 'active' OR v_transaction.reversal_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'الحركة المالية المرتبطة بالصرف غير نشطة أو سبق عكسها';
  END IF;

  v_reversal_entry_id := public.reverse_transaction_journal(
    v_payment.transaction_id,
    'عكس صرف تسوية: ' || btrim(p_reason)
  );

  UPDATE public.transactions
  SET status = 'cancelled',
      reversal_journal_entry_id = v_reversal_entry_id
  WHERE id = v_payment.transaction_id;

  UPDATE public.settlement_payments
  SET status = 'reversed',
      reversal_journal_entry_id = v_reversal_entry_id,
      reversed_at = now(),
      reversed_by = auth.uid(),
      reversal_reason = btrim(p_reason)
  WHERE id = p_payment_id;

  INSERT INTO public.transaction_audit_log (
    transaction_id, action, old_data, new_data, reason, performed_by
  ) VALUES (
    v_transaction.id, 'cancelled', to_jsonb(v_transaction),
    jsonb_build_object('status', 'cancelled', 'reversal_journal_entry_id', v_reversal_entry_id, 'settlement_payment_id', p_payment_id),
    btrim(p_reason), auth.uid()
  );

  RETURN v_reversal_entry_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.reverse_project_owner_closure_payment(p_payment_id uuid, p_reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_payment public.project_closure_payments%ROWTYPE;
  v_transaction public.transactions%ROWTYPE;
  v_reversal uuid;
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(),'')<>'owner' THEN
    RAISE EXCEPTION 'عكس صرف مستحقات المالك متاح للمالك فقط';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason))<3 THEN
    RAISE EXCEPTION 'يجب إدخال سبب واضح لعكس الصرف';
  END IF;
  SELECT * INTO v_payment FROM public.project_closure_payments WHERE id=p_payment_id FOR UPDATE;
  IF NOT FOUND OR v_payment.status<>'completed' THEN
    RAISE EXCEPTION 'عملية الصرف غير موجودة أو معكوسة مسبقًا';
  END IF;
  SELECT * INTO v_transaction FROM public.transactions WHERE id=v_payment.transaction_id FOR UPDATE;
  IF NOT FOUND OR v_transaction.status<>'active' OR v_transaction.reversal_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION 'الحركة المالية المرتبطة بالصرف غير نشطة أو سبق عكسها';
  END IF;
  v_reversal := public.reverse_transaction_journal(v_payment.transaction_id,p_reason);
  UPDATE public.transactions SET status='cancelled',reversal_journal_entry_id=v_reversal
  WHERE id=v_payment.transaction_id AND status='active';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر عكس الحركة المالية المرتبطة بالصرف'; END IF;
  UPDATE public.project_closure_payments SET status='reversed',reversal_journal_entry_id=v_reversal,
    reversed_at=now(),reversed_by=auth.uid(),reversal_reason=btrim(p_reason)
  WHERE id=p_payment_id AND status='completed';
  IF NOT FOUND THEN RAISE EXCEPTION 'تعذر تحديث حالة الصرف'; END IF;
  INSERT INTO public.transaction_audit_log(transaction_id,action,old_data,new_data,reason,performed_by)
  VALUES(v_transaction.id,'cancelled',to_jsonb(v_transaction),
    jsonb_build_object('payment_id',p_payment_id,'status','reversed','reversal_journal_entry_id',v_reversal),
    btrim(p_reason),auth.uid());
  RETURN v_reversal;
END;
$function$
;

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

CREATE OR REPLACE FUNCTION public.validate_party_loss_recovery_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    recovery_row public.party_loss_ledger%ROWTYPE;
    original_row public.party_loss_ledger%ROWTYPE;
    already_recovered numeric(14,2);
BEGIN
    SELECT * INTO recovery_row
    FROM public.party_loss_ledger
    WHERE id = NEW.recovery_entry_id;

    SELECT * INTO original_row
    FROM public.party_loss_ledger
    WHERE id = NEW.original_loss_entry_id
    FOR UPDATE;

    IF recovery_row.id IS NULL OR original_row.id IS NULL THEN
        RAISE EXCEPTION 'Loss entry not found';
    END IF;

    IF recovery_row.entry_type <> 'loss_recovered'
       OR original_row.entry_type <> 'loss_created' THEN
        RAISE EXCEPTION 'Invalid loss entry types';
    END IF;

    IF recovery_row.project_id <> original_row.project_id
       OR recovery_row.party_type <> original_row.party_type
       OR recovery_row.person_id IS DISTINCT FROM original_row.person_id THEN
        RAISE EXCEPTION 'Loss entries must belong to the same party and project';
    END IF;

    SELECT COALESCE(SUM(amount), 0)
    INTO already_recovered
    FROM public.party_loss_recovery_links
    WHERE original_loss_entry_id = NEW.original_loss_entry_id
      AND id <> NEW.id;

    IF already_recovered + NEW.amount > original_row.amount THEN
        RAISE EXCEPTION 'Recovery exceeds original loss amount';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_recovery_total()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    recovery_amount numeric(14,2);
    linked_amount numeric(14,2);
BEGIN
    SELECT amount INTO recovery_amount
    FROM public.party_loss_ledger
    WHERE id = NEW.recovery_entry_id
    FOR UPDATE;

    SELECT COALESCE(SUM(amount), 0)
    INTO linked_amount
    FROM public.party_loss_recovery_links
    WHERE recovery_entry_id = NEW.recovery_entry_id
      AND id <> NEW.id;

    IF linked_amount + NEW.amount > recovery_amount THEN
        RAISE EXCEPTION 'Linked recovery exceeds recovery entry amount';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_settlement_recoveries()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.status = 'approved' THEN
        IF EXISTS (
            SELECT 1
            FROM public.party_loss_ledger r
            LEFT JOIN (
                SELECT
                    recovery_entry_id,
                    SUM(amount) AS linked_amount
                FROM public.party_loss_recovery_links
                GROUP BY recovery_entry_id
            ) l ON l.recovery_entry_id = r.id
            WHERE r.settlement_id = NEW.id
              AND r.entry_type = 'loss_recovered'
              AND COALESCE(l.linked_amount, 0) <> r.amount
        ) THEN
            RAISE EXCEPTION
                'Cannot approve settlement: recovery entries are not fully linked';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_unit_installment_allocation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  v_receipt public.unit_sale_receipts%rowtype;
  v_installment public.unit_installments%rowtype;
  v_allocated numeric(18,2);
  v_installment_allocated numeric(18,2);
begin
  select * into v_receipt
  from public.unit_sale_receipts
  where id = new.receipt_id and status = 'completed'
  for update;
  if not found then raise exception 'إيصال التحصيل غير موجود أو غير مكتمل'; end if;

  select * into v_installment
  from public.unit_installments
  where id = new.installment_id
  for update;
  if not found then raise exception 'القسط غير موجود'; end if;

  if not exists (
    select 1 from public.unit_sales s
    where s.id = v_installment.sale_id
      and s.id = v_receipt.sale_id
      and s.status = 'active'
  ) then
    raise exception 'القسط والإيصال لا يتبعان عقد البيع نفسه أو أن العقد غير نشط';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(new.receipt_id::text, 0));
  select coalesce(sum(a.amount),0) into v_allocated
  from public.unit_installment_allocations a
  where a.receipt_id = new.receipt_id
    and (tg_op <> 'UPDATE' or a.id <> new.id);

  if v_allocated + new.amount > v_receipt.amount then
    raise exception 'إجمالي توزيع الإيصال يتجاوز قيمة التحصيل';
  end if;

  select coalesce(sum(a.amount),0) into v_installment_allocated
  from public.unit_installment_allocations a
  where a.installment_id = new.installment_id
    and (tg_op <> 'UPDATE' or a.id <> new.id);

  if v_installment_allocated + new.amount > v_installment.amount then
    raise exception 'إجمالي المسدد للقسط يتجاوز قيمة القسط';
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_unit_installment_amount()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  v_sale public.unit_sales%rowtype;
  v_scheduled numeric(18,2);
begin
  select * into v_sale from public.unit_sales
  where id = new.sale_id and status = 'active'
  for update;
  if not found then raise exception 'لا يمكن جدولة أقساط لعقد غير نشط'; end if;

  perform pg_advisory_xact_lock(hashtextextended(new.sale_id::text, 1));
  select coalesce(sum(i.amount),0) into v_scheduled
  from public.unit_installments i
  where i.sale_id = new.sale_id
    and (tg_op <> 'UPDATE' or i.id <> new.id);

  if v_scheduled + new.amount > v_sale.sale_price then
    raise exception 'إجمالي الأقساط يتجاوز سعر عقد البيع';
  end if;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_unit_sale_receipt()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_sale public.unit_sales%rowtype;
 v_collected numeric(18,2);
begin
 select * into v_sale from public.unit_sales where id=new.sale_id and status='active' for update;
 if not found then raise exception 'عقد بيع الوحدة غير موجود أو ملغي'; end if;
 select coalesce(sum(amount),0) into v_collected
 from public.unit_sale_receipts
 where sale_id=new.sale_id and status='completed';
 if new.status='completed' and v_collected+new.amount>v_sale.sale_price then
  raise exception 'إجمالي التحصيلات سيتجاوز قيمة عقد البيع';
 end if;
 return new;
end;
$function$
;

set local check_function_bodies = on;

CREATE TRIGGER protect_account_identity_after_posting_trigger BEFORE UPDATE OF account_type, project_id, owner_person_id, currency ON accounts FOR EACH ROW EXECUTE FUNCTION protect_account_identity_after_posting();

CREATE TRIGGER set_account_normal_balance BEFORE INSERT OR UPDATE OF account_type, normal_balance ON accounts FOR EACH ROW EXECUTE FUNCTION set_account_normal_balance();

CREATE TRIGGER protect_journal_entry BEFORE DELETE OR UPDATE ON journal_entries FOR EACH ROW EXECUTE FUNCTION protect_posted_journal_entry();

CREATE TRIGGER protect_journal_lines BEFORE INSERT OR DELETE OR UPDATE ON journal_lines FOR EACH ROW EXECUTE FUNCTION protect_posted_journal_lines();

CREATE TRIGGER protect_linked_loss_ledger BEFORE DELETE OR UPDATE ON party_loss_ledger FOR EACH ROW EXECUTE FUNCTION protect_linked_loss_ledger();

CREATE TRIGGER protect_approved_loss_recovery_link BEFORE INSERT OR DELETE OR UPDATE ON party_loss_recovery_links FOR EACH ROW EXECUTE FUNCTION protect_approved_loss_recovery_link();

CREATE TRIGGER validate_party_loss_recovery_link BEFORE INSERT OR UPDATE ON party_loss_recovery_links FOR EACH ROW EXECUTE FUNCTION validate_party_loss_recovery_link();

CREATE TRIGGER validate_recovery_total BEFORE INSERT OR UPDATE ON party_loss_recovery_links FOR EACH ROW EXECUTE FUNCTION validate_recovery_total();

CREATE TRIGGER prevent_overlapping_project_settlements_trigger BEFORE INSERT OR UPDATE OF project_id, period_start, period_end, status ON project_settlements FOR EACH ROW EXECUTE FUNCTION prevent_overlapping_project_settlements();

CREATE TRIGGER validate_settlement_recoveries BEFORE INSERT OR UPDATE ON project_settlements FOR EACH ROW EXECUTE FUNCTION validate_settlement_recoveries();

CREATE TRIGGER trg_validate_unit_installment_allocation BEFORE INSERT OR UPDATE ON unit_installment_allocations FOR EACH ROW EXECUTE FUNCTION validate_unit_installment_allocation();

CREATE TRIGGER trg_validate_unit_installment_amount BEFORE INSERT OR UPDATE ON unit_installments FOR EACH ROW EXECUTE FUNCTION validate_unit_installment_amount();

CREATE TRIGGER prevent_unsettled_reservation_transition BEFORE UPDATE OF status ON unit_reservations FOR EACH ROW EXECUTE FUNCTION prevent_unsettled_unit_reservation_transition();

CREATE TRIGGER sync_unit_status_after_reservation AFTER INSERT OR UPDATE OF status ON unit_reservations FOR EACH ROW EXECUTE FUNCTION sync_unit_reservation_status();

CREATE TRIGGER allocate_unit_receipt_installments AFTER INSERT ON unit_sale_receipts FOR EACH ROW EXECUTE FUNCTION allocate_unit_receipt_to_installments();

CREATE TRIGGER validate_unit_sale_receipt_before_insert BEFORE INSERT ON unit_sale_receipts FOR EACH ROW EXECUTE FUNCTION validate_unit_sale_receipt();

CREATE TRIGGER sync_unit_status_after_sale AFTER INSERT OR UPDATE OF status ON unit_sales FOR EACH ROW EXECUTE FUNCTION sync_project_unit_sale_status();

CREATE TRIGGER trg_convert_reservation_on_unit_sale AFTER INSERT OR UPDATE OF status ON unit_sales FOR EACH ROW EXECUTE FUNCTION convert_active_reservations_on_unit_sale();

CREATE TRIGGER trg_guard_unit_sale_lifecycle BEFORE DELETE OR UPDATE OF status ON unit_sales FOR EACH ROW EXECUTE FUNCTION guard_unit_sale_lifecycle();

CREATE TRIGGER protect_user_profile_role_trigger BEFORE UPDATE ON user_profiles FOR EACH ROW EXECUTE FUNCTION protect_user_profile_role();

revoke all on function public.allocate_unit_receipt_to_installments() from public, anon, authenticated;

revoke all on function public.approve_project_settlement(uuid) from public, anon, authenticated;

revoke all on function public.can_prepare_settlement(uuid) from public, anon, authenticated;

revoke all on function public.cancel_transaction(uuid, text) from public, anon, authenticated;

revoke all on function public.close_project_after_reconciliation(uuid, uuid, date, text) from public, anon, authenticated;

revoke all on function public.convert_active_reservations_on_unit_sale() from public, anon, authenticated;

revoke all on function public.create_account_with_opening_balance(text, text, uuid, uuid, text, numeric, text) from public, anon, authenticated;

revoke all on function public.create_unit_installment_schedule(uuid, integer, date) from public, anon, authenticated;

revoke all on function public.current_user_role() from public, anon, authenticated;

revoke all on function public.edit_transaction(uuid, text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, text, uuid) from public, anon, authenticated;

revoke all on function public.get_party_loss_balance(uuid, text, uuid) from public, anon, authenticated;

revoke all on function public.get_party_opening_loss(uuid, text, uuid, date) from public, anon, authenticated;

revoke all on function public.get_project_financial_result(uuid, date, date) from public, anon, authenticated;

revoke all on function public.guard_unit_sale_lifecycle() from public, anon, authenticated;

revoke all on function public.post_journal_entry(uuid) from public, anon, authenticated;

revoke all on function public.prepare_project_settlement(uuid) from public, anon, authenticated;

revoke all on function public.prepare_project_settlement_v2(uuid) from public, anon, authenticated;

revoke all on function public.prevent_overlapping_project_settlements() from public, anon, authenticated;

revoke all on function public.prevent_unsettled_unit_reservation_transition() from public, anon, authenticated;

revoke all on function public.protect_account_identity_after_posting() from public, anon, authenticated;

revoke all on function public.protect_approved_loss_recovery_link() from public, anon, authenticated;

revoke all on function public.protect_linked_loss_ledger() from public, anon, authenticated;

revoke all on function public.protect_posted_journal_entry() from public, anon, authenticated;

revoke all on function public.protect_posted_journal_lines() from public, anon, authenticated;

revoke all on function public.protect_user_profile_role() from public, anon, authenticated;

revoke all on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid) from public, anon, authenticated;

revoke all on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, uuid) from public, anon, authenticated;

revoke all on function public.record_investor_settlement_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public, anon, authenticated;

revoke all on function public.record_project_cost(uuid, text, numeric, timestamp with time zone, text, uuid, uuid) from public, anon, authenticated;

revoke all on function public.record_project_owner_closure_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public, anon, authenticated;

revoke all on function public.record_unit_reservation_deposit(uuid, uuid, numeric, timestamp with time zone, text, uuid) from public, anon, authenticated;

revoke all on function public.record_unit_reservation_deposit_refund(uuid, uuid, numeric, timestamp with time zone, text, uuid) from public, anon, authenticated;

revoke all on function public.record_unit_sale_receipt(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public, anon, authenticated;

revoke all on function public.reverse_investor_settlement_payment(uuid, text) from public, anon, authenticated;

revoke all on function public.reverse_project_owner_closure_payment(uuid, text) from public, anon, authenticated;

revoke all on function public.reverse_transaction_journal(uuid, text) from public, anon, authenticated;

revoke all on function public.rls_auto_enable() from public, anon, authenticated;

revoke all on function public.set_account_normal_balance() from public, anon, authenticated;

revoke all on function public.sync_project_unit_sale_status() from public, anon, authenticated;

revoke all on function public.sync_unit_reservation_status() from public, anon, authenticated;

revoke all on function public.validate_party_loss_recovery_link() from public, anon, authenticated;

revoke all on function public.validate_recovery_total() from public, anon, authenticated;

revoke all on function public.validate_settlement_recoveries() from public, anon, authenticated;

revoke all on function public.validate_unit_installment_allocation() from public, anon, authenticated;

revoke all on function public.validate_unit_installment_amount() from public, anon, authenticated;

revoke all on function public.validate_unit_sale_receipt() from public, anon, authenticated;

grant execute on all functions in schema public to service_role;

commit;