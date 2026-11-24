BEGIN;
-- Active investor agreements are open-ended. Only an explicit termination
-- may carry valid_to; ordinary edits must not schedule automatic expiry.
ALTER POLICY agreements_tenant_insert ON public.agreements
WITH CHECK (
  organization_id = private.current_organization_id()
  AND private.has_financial_role(organization_id, ARRAY['organization_owner','accountant'])
  AND is_terminated = false
  AND valid_to IS NULL
);

ALTER POLICY agreements_tenant_update ON public.agreements
USING (
  organization_id = private.current_organization_id()
  AND private.has_financial_role(organization_id, ARRAY['organization_owner','accountant'])
)
WITH CHECK (
  organization_id = private.current_organization_id()
  AND private.has_financial_role(organization_id, ARRAY['organization_owner','accountant'])
  AND (is_terminated OR valid_to IS NULL)
);
COMMIT;
