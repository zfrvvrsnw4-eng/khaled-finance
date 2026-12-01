begin;
drop policy if exists commercial_warehouses_insert on public.commercial_warehouses;
create policy commercial_warehouses_insert on public.commercial_warehouses
for insert to authenticated
with check (
  organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator']))
  and (
    project_id is null
    or exists (
      select 1 from public.projects p
      where p.id = project_id
        and p.organization_id = organization_id
        and p.project_type = 'commercial'
        and p.status = 'active'
    )
  )
);
drop policy if exists commercial_warehouses_update on public.commercial_warehouses;
create policy commercial_warehouses_update on public.commercial_warehouses
for update to authenticated
using (
  organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator']))
)
with check (
  organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator']))
  and (
    project_id is null
    or exists (
      select 1 from public.projects p
      where p.id = project_id
        and p.organization_id = organization_id
        and p.project_type = 'commercial'
        and p.status = 'active'
    )
  )
);
commit;