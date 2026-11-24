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
  'sale_refund:' || f.id::text, 'sale_refund'::text, f.id,
  u.project_id, u.id, s.id, NULL::uuid, f.refund_date,
  'رد تحصيل بيع وحدة'::text, 'out'::text, f.amount, 0::numeric(18,2),
  f.amount, COALESCE(f.notes,'رد كامل لإيصال تحصيل بيع الوحدة'),
  a.account_name, 'completed'::text, s.buyer_name, s.buyer_phone,
  u.unit_code, NULL::integer, NULL::date
FROM public.unit_sale_refunds f
JOIN public.unit_sales s ON s.id=f.sale_id
JOIN public.project_units u ON u.id=s.unit_id
LEFT JOIN public.accounts a ON a.id=f.account_id
UNION ALL
SELECT
  'sale_cancel:' || c.id::text, 'sale_cancellation'::text, c.id,
  u.project_id, u.id, s.id, NULL::uuid, c.cancelled_at,
  'إلغاء عقد بيع وحدة'::text, 'memo'::text, 0::numeric(18,2),
  0::numeric(18,2), 0::numeric(18,2), c.reason, NULL::text,
  'cancelled'::text, s.buyer_name, s.buyer_phone, u.unit_code,
  NULL::integer, NULL::date
FROM public.unit_sale_cancellations c
JOIN public.unit_sales s ON s.id=c.sale_id
JOIN public.project_units u ON u.id=s.unit_id;
