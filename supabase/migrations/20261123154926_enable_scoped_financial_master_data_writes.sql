-- Complete the tenant-scoped master-data write surface.
-- RLS policies are the authorization boundary; grants only make the approved operations callable.
begin;

grant insert, update, delete on table public.accounts to authenticated;
grant insert, update, delete on table public.agreements to authenticated;
grant insert, update, delete on table public.people to authenticated;
grant insert, update, delete on table public.projects to authenticated;
grant insert, update on table public.project_units to authenticated;
grant insert, update on table public.unit_reservations to authenticated;
grant insert on table public.unit_sales to authenticated;
grant insert on table public.project_settlements to authenticated;

drop policy if exists accounts_tenant_delete on public.accounts;
create policy accounts_tenant_delete on public.accounts
for delete to authenticated
using (organization_id = private.current_organization_id()
  and private.has_org_role(organization_id, array['organization_owner']));

drop policy if exists agreements_tenant_delete on public.agreements;
create policy agreements_tenant_delete on public.agreements
for delete to authenticated
using (organization_id = private.current_organization_id()
  and private.has_org_role(organization_id, array['organization_owner']));

drop policy if exists people_tenant_delete on public.people;
create policy people_tenant_delete on public.people
for delete to authenticated
using (organization_id = private.current_organization_id()
  and private.has_org_role(organization_id, array['organization_owner']));

drop policy if exists projects_tenant_delete on public.projects;
create policy projects_tenant_delete on public.projects
for delete to authenticated
using (organization_id = private.current_organization_id()
  and private.has_org_role(organization_id, array['organization_owner']));

drop policy if exists project_settlements_tenant_insert on public.project_settlements;
create policy project_settlements_tenant_insert on public.project_settlements
for insert to authenticated
with check (
  organization_id = private.current_organization_id()
  and private.has_org_role(organization_id, array['organization_owner','accountant','operator'])
  and status = 'draft'
);

commit;
