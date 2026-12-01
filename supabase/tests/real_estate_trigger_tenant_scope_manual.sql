-- Run ONLY against khaled-finance-commercial-dev.
-- Read-only catalog and data-integrity regression checks; no fixtures or mutations.

WITH functions AS (
  SELECT
    max(pg_get_functiondef(p.oid)) FILTER (WHERE p.proname = 'allocate_unit_receipt_to_installments') AS allocation_fn,
    max(pg_get_functiondef(p.oid)) FILTER (WHERE p.proname = 'convert_active_reservations_on_unit_sale') AS conversion_fn,
    max(p.proconfig) FILTER (WHERE p.proname = 'allocate_unit_receipt_to_installments') AS allocation_config,
    max(p.proconfig) FILTER (WHERE p.proname = 'convert_active_reservations_on_unit_sale') AS conversion_config
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN ('allocate_unit_receipt_to_installments', 'convert_active_reservations_on_unit_sale')
)
SELECT jsonb_build_object(
  'checks', jsonb_build_object(
    'allocation_receipt_guard', allocation_fn LIKE '%require_financial_record_org(''unit_sale_receipts''%',
    'allocation_sale_guard', allocation_fn LIKE '%require_financial_record_org(''unit_sales''%',
    'allocation_scoped_installments', allocation_fn LIKE '%i.organization_id = NEW.organization_id%',
    'conversion_sale_unit_guards',
      conversion_fn LIKE '%require_financial_record_org(''unit_sales''%'
      AND conversion_fn LIKE '%require_financial_record_org(''project_units''%',
    'conversion_reservation_deposit_guards',
      conversion_fn LIKE '%require_financial_record_org(''unit_reservations''%'
      AND conversion_fn LIKE '%require_financial_record_org(''unit_reservation_deposits''%',
    'conversion_balance_guard', conversion_fn LIKE '%v_liability_balance < v_apply%',
    'fixed_search_path',
      allocation_config @> ARRAY['search_path=pg_catalog, public, private, pg_temp']
      AND conversion_config @> ARRAY['search_path=pg_catalog, public, private, pg_temp'],
    'api_execute_revoked',
      NOT has_function_privilege('public', 'public.allocate_unit_receipt_to_installments()', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.allocate_unit_receipt_to_installments()', 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.allocate_unit_receipt_to_installments()', 'EXECUTE')
      AND NOT has_function_privilege('public', 'public.convert_active_reservations_on_unit_sale()', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.convert_active_reservations_on_unit_sale()', 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.convert_active_reservations_on_unit_sale()', 'EXECUTE')
  ),
  'integrity', jsonb_build_object(
    'sale_unit_mismatches', (SELECT count(*) FROM public.unit_sales s JOIN public.project_units u ON u.id = s.unit_id WHERE s.organization_id <> u.organization_id),
    'receipt_sale_mismatches', (SELECT count(*) FROM public.unit_sale_receipts r JOIN public.unit_sales s ON s.id = r.sale_id WHERE r.organization_id <> s.organization_id),
    'allocation_installment_mismatches', (SELECT count(*) FROM public.unit_installment_allocations a JOIN public.unit_installments i ON i.id = a.installment_id WHERE a.organization_id <> i.organization_id),
    'allocation_receipt_mismatches', (SELECT count(*) FROM public.unit_installment_allocations a JOIN public.unit_sale_receipts r ON r.id = a.receipt_id WHERE a.organization_id <> r.organization_id)
  )
) AS result
FROM functions;
