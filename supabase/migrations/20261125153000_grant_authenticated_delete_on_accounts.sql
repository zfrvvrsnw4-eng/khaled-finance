-- Grant the table-level DELETE privilege required by the existing RLS policy.
-- The existing accounts_tenant_delete_unused_archived policy remains the row-level gate:
-- same organization, organization_owner, archived account, and zero opening balance.
-- Foreign keys continue to prevent deletion of accounts referenced by financial history.
GRANT DELETE ON TABLE public.accounts TO authenticated;
