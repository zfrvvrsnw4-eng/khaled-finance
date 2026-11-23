-- Organization-scoped master-data write policies; table grants are intentionally separate.

begin;

drop policy if exists accounts_tenant_update on public.accounts;

create policy accounts_tenant_update on public.accounts for update to authenticated using (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text]))) with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists agreements_tenant_insert on public.agreements;

create policy agreements_tenant_insert on public.agreements for insert to authenticated with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists agreements_tenant_update on public.agreements;

create policy agreements_tenant_update on public.agreements for update to authenticated using (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text]))) with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists people_tenant_insert on public.people;

create policy people_tenant_insert on public.people for insert to authenticated with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists people_tenant_update on public.people;

create policy people_tenant_update on public.people for update to authenticated using (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text]))) with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists project_units_tenant_insert on public.project_units;

create policy project_units_tenant_insert on public.project_units for insert to authenticated with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists project_units_tenant_update on public.project_units;

create policy project_units_tenant_update on public.project_units for update to authenticated using (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text]))) with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists projects_tenant_insert on public.projects;

create policy projects_tenant_insert on public.projects for insert to authenticated with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists projects_tenant_update on public.projects;

create policy projects_tenant_update on public.projects for update to authenticated using (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text]))) with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists unit_reservations_tenant_insert on public.unit_reservations;

create policy unit_reservations_tenant_insert on public.unit_reservations for insert to authenticated with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists unit_reservations_tenant_update on public.unit_reservations;

create policy unit_reservations_tenant_update on public.unit_reservations for update to authenticated using (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text]))) with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

drop policy if exists unit_sales_tenant_insert on public.unit_sales;

create policy unit_sales_tenant_insert on public.unit_sales for insert to authenticated with check (((organization_id = private.current_organization_id()) AND private.has_org_role(organization_id, ARRAY['organization_owner'::text, 'accountant'::text, 'operator'::text])));

commit;