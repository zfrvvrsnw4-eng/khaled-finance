BEGIN;
-- Unit sales are operational entries. Keep accountant out of the sale-insert
-- path because reservation-to-sale conversion is restricted to owner/operator.
ALTER POLICY unit_sales_tenant_insert ON public.unit_sales
WITH CHECK (
  organization_id = private.current_organization_id()
  AND private.has_financial_role(organization_id, ARRAY['organization_owner','operator'])
);
COMMIT;
