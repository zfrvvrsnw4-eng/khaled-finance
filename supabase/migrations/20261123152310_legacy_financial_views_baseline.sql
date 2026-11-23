create or replace view public.project_real_estate_financial_summary with (security_invoker=true) as
 WITH transaction_totals AS (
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

create or replace view public.project_unit_sales_summary with (security_invoker=true) as
 WITH unit_totals AS (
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

create or replace view public.unit_customer_statement with (security_invoker=true) as
 SELECT event_id,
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

create or replace view public.unit_customer_statement_events with (security_invoker=true) as
 SELECT 'reservation:'::text || r.id::text AS event_id,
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

create or replace view public.unit_installment_balances with (security_invoker=true) as
 SELECT i.id AS installment_id,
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
