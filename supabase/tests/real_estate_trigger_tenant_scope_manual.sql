-- Run ONLY against khaled-finance-commercial-dev. Read-only catalog and integrity assertions.
-- This is a database-level regression check, not a browser E2E or adversarial tenant test.
BEGIN;

CREATE TEMP TABLE real_estate_tenant_scope_qa (
  test text PRIMARY KEY,
  passed boolean NOT NULL
);

DO $qa$
DECLARE
  v_alloc text;
  v_convert text;
BEGIN
  SELECT pg_get_functiondef(p.oid)
    INTO v_alloc
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = 'allocate_unit_receipt_to_installments'
     AND p.pronargs = 0;

  SELECT pg_get_functiondef(p.oid)
    INTO v_convert
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = 'convert_active_reservations_on_unit_sale'
     AND p.pronargs = 0;

  INSERT INTO real_estate_tenant_scope_qa VALUES
    ('allocation_function_exists_and_checks_receipt_tenant',
      v_alloc IS NOT NULL AND v_alloc LIKE '%require_financial_record_org(''unit_sale_receipts''%'),
    ('allocation_function_checks_sale_tenant',
      v_alloc IS NOT NULL AND v_alloc LIKE '%require_financial_record_org(''unit_sales''%'),
    ('allocation_query_scopes_installments_and_allocations',
      v_alloc IS NOT NULL AND v_alloc LIKE '%i.organization_id = NEW.organization_id%'
        AND v_alloc LIKE '%a.organization_id = NEW.organization_id%'),
    ('conversion_checks_sale_and_unit_tenant',
      v_convert IS NOT NULL AND v_convert LIKE '%require_financial_record_org(''unit_sales''%'
        AND v_convert LIKE '%require_financial_record_org(''project_units''%'),
    ('conversion_checks_reservation_and_deposit_tenant',
      v_convert IS NOT NULL AND v_convert LIKE '%require_financial_record_org(''unit_reservations''%'
        AND v_convert LIKE '%require_financial_record_org(''unit_reservation_deposits''%'),
    ('conversion_scopes_deposit_refunds_and_application_reversals',
      v_convert IS NOT NULL AND v_convert LIKE '%x.organization_id = NEW.organization_id%'),
    ('conversion_preserves_liability_balance_guard',
      v_convert IS NOT NULL AND v_convert LIKE '%v_liability_balance < v_apply%'),
    ('both_functions_use_fixed_search_path',
      (SELECT p.proconfig @> ARRAY['search_path=pg_catalog, public, private, pg_temp']
         FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'allocate_unit_receipt_to_installments')
      AND
      (SELECT p.proconfig @> ARRAY['search_path=pg_catalog, public, private, pg_temp']
         FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'convert_active_reservations_on_unit_sale'),
    ('trigger_functions_not_directly_executable_by_api_roles',
      NOT has_function_privilege('public', 'public.allocate_unit_receipt_to_installments()', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.allocate_unit_receipt_to_installments()', 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.allocate_unit_receipt_to_installments()', 'EXECUTE')
      AND NOT has_function_privilege('public', 'public.convert_active_reservations_on_unit_sale()', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.convert_active_reservations_on_unit_sale()', 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.convert_active_reservations_on_unit_sale()', 'EXECUTE'));

  INSERT INTO real_estate_tenant_scope_qa
  SELECT 'existing_real_estate_rows_have_no_cross_tenant_links',
    (SELECT count(*) FROM public.unit_sales s
      JOIN public.project_units u ON u.id = s.unit_id
     WHERE s.organization_id <> u.organization_id) = 0
    AND (SELECT count(*) FROM public.unit_sale_receipts r
      JOIN public.unit_sales s ON s.id = r.sale_id
     WHERE r.organization_id <> s.organization_id) = 0
    AND (SELECT count(*) FROM public.unit_installment_allocations a
      JOIN public.unit_installments i ON i.id = a.installment_id
     WHERE a.organization_id <> i.organization_id) = 0
    AND (SELECT count(*) FROM public.unit_installment_allocations a
      JOIN public.unit_sale_receipts r ON r.id = a.receipt_id
     WHERE a.organization_id <> r.organization_id) = 0;
END
$qa$;

DO $qa$
DECLARE
  v_failed text;
BEGIN
  SELECT string_agg(test, ', ')
    INTO v_failed
    FROM real_estate_tenant_scope_qa
   WHERE NOT passed;

  IF v_failed IS NOT NULL THEN
    RAISE EXCEPTION 'Real-estate tenant-scope regression failed: %', v_failed;
  END IF;
END
$qa$;

SELECT test, passed, 'PASS' AS status
  FROM real_estate_tenant_scope_qa
 ORDER BY test;

ROLLBACK;
