begin;
drop index if exists public.projects_organization_id_id_uq;
create index if not exists commercial_product_categories_parent_org_idx
  on public.commercial_product_categories(organization_id,parent_id);
create index if not exists commercial_products_category_org_idx
  on public.commercial_products(organization_id,category_id);
create index if not exists commercial_stock_movements_created_by_idx
  on public.commercial_stock_movements(created_by);
create index if not exists commercial_stock_movements_project_org_idx
  on public.commercial_stock_movements(organization_id,project_id);
create index if not exists commercial_stock_movements_warehouse_org_idx
  on public.commercial_stock_movements(organization_id,warehouse_id);
commit;