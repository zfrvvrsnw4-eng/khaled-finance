BEGIN;

-- Enforce subscription entitlement at the database boundary for all direct
-- client writes to tenant financial and real-estate tables. UI gating alone
-- is insufficient because authenticated clients can call the Data API directly.
-- Existing permissive role/tenant policies remain in force; this restrictive
-- policy only adds the active-subscription requirement.
DO $$
DECLARE
  v_table text;
  v_tables text[] := ARRAY[
    'accounts',
    'agreements',
    'people',
    'project_settlements',
    'project_units',
    'projects',
    'unit_reservations',
    'unit_sales'
  ];
BEGIN
  FOREACH v_table IN ARRAY v_tables LOOP
    EXECUTE format('DROP POLICY IF EXISTS subscription_entitlement_gate ON public.%I', v_table);
    EXECUTE format(
      'CREATE POLICY subscription_entitlement_gate ON public.%I AS RESTRICTIVE FOR ALL TO authenticated USING (private.has_active_financial_access(organization_id) OR private.is_platform_admin()) WITH CHECK (private.has_active_financial_access(organization_id) OR private.is_platform_admin())',
      v_table
    );
  END LOOP;
END
$$;

COMMIT;
