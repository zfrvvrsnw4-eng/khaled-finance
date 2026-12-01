-- Allow organization owners to permanently remove only unused archived accounts.
-- Historical or referenced accounts remain protected by the existing foreign keys.
DROP POLICY IF EXISTS accounts_tenant_delete_unused_archived ON public.accounts;

CREATE POLICY accounts_tenant_delete_unused_archived
ON public.accounts
FOR DELETE
TO authenticated
USING (
  organization_id = private.current_organization_id()
  AND private.has_financial_role(organization_id, ARRAY['organization_owner']::text[])
  AND is_active = false
  AND COALESCE(opening_balance, 0) = 0
);
