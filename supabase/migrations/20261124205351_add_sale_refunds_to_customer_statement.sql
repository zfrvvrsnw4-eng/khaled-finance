CREATE OR REPLACE VIEW public.unit_customer_statement
WITH (security_invoker = true)
AS
SELECT
  event_id, source_type, source_id, project_id, unit_id, sale_id, reservation_id,
  event_date, event_type, direction, amount, paid_amount, remaining_amount,
  description, account_name, status, buyer_name, buyer_phone, unit_code,
  installment_no, due_date
FROM public.unit_customer_statement_events
WHERE source_type <> 'reservation_application'
  AND (source_type <> 'sale_receipt' OR status = 'completed')
  AND NOT (source_type = 'sale_contract' AND status = 'cancelled')
UNION ALL
SELECT
  'sale_refund:' || f.id::text AS event_id,
  'sale_refund'::text AS source_type,
  f.id AS source_id,
  u.project_id,
  u.id AS unit_id,
  s.id AS sale_id,
  NULL::uuid AS reservation_id,
  f.refund_date AS event_date,
  'رد تحصيل بيع وحدة'::text AS event_type,
  'out'::text AS direction,
  f.amount,
  0::numeric(18,2) AS paid_amount,
  f.amount AS remaining_amount,
  COALESCE(f.notes,'رد كامل لإيصال تحصيل بيع الوحدة') AS description,
  a.account_name,
  'completed'::text AS status,
  s.buyer_name,
  s.buyer_phone,
  u.unit_code,
  NULL::integer AS installment_no,
  NULL::date AS due_date
FROM public.unit_sale_refunds f
JOIN public.unit_sales s ON s.id=f.sale_id
JOIN public.project_units u ON u.id=s.unit_id
LEFT JOIN public.accounts a ON a.id=f.account_id;
