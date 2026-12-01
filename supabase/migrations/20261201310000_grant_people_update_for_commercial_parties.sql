BEGIN;

-- CommercialParties toggles active status using a tenant-scoped UPDATE.
-- The existing people_tenant_update RLS policy remains the authorization boundary.
GRANT UPDATE ON TABLE public.people TO authenticated;

COMMIT;
