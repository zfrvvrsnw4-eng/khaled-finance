begin;
create unique index if not exists projects_organization_id_id_uq on public.projects(organization_id,id);

alter table public.commercial_product_categories
  drop constraint if exists commercial_product_categories_parent_id_fkey;
alter table public.commercial_product_categories
  add constraint commercial_product_categories_parent_org_fk
  foreign key (organization_id,parent_id)
  references public.commercial_product_categories(organization_id,id)
  on delete restrict;

alter table public.commercial_warehouses
  drop constraint if exists commercial_warehouses_project_id_fkey;
alter table public.commercial_warehouses
  add constraint commercial_warehouses_project_org_fk
  foreign key (organization_id,project_id)
  references public.projects(organization_id,id)
  on delete restrict;

alter table public.commercial_stock_movements
  drop constraint if exists commercial_stock_movements_project_id_fkey;
alter table public.commercial_stock_movements
  add constraint commercial_stock_project_org_fk
  foreign key (organization_id,project_id)
  references public.projects(organization_id,id)
  on delete restrict;
commit;