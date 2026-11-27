begin;

create table public.commercial_product_categories (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  name text not null check (length(trim(name)) between 1 and 100),
  parent_id uuid references public.commercial_product_categories(id) on delete restrict,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (organization_id, id)
);
create unique index commercial_product_categories_name_uq
  on public.commercial_product_categories(organization_id, lower(name), coalesce(parent_id, '00000000-0000-0000-0000-000000000000'::uuid));

create table public.commercial_products (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  category_id uuid,
  sku text,
  barcode text,
  product_name text not null check (length(trim(product_name)) between 1 and 180),
  description text,
  base_unit text not null default 'قطعة' check (length(trim(base_unit)) between 1 and 30),
  track_stock boolean not null default true,
  purchase_price numeric(14,2) not null default 0 check (purchase_price >= 0),
  sale_price numeric(14,2) not null default 0 check (sale_price >= 0),
  reorder_level numeric(14,3) not null default 0 check (reorder_level >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, id),
  constraint commercial_products_category_org_fk
    foreign key (organization_id, category_id)
    references public.commercial_product_categories(organization_id, id)
    on delete restrict
);
create unique index commercial_products_sku_uq
  on public.commercial_products(organization_id, lower(sku)) where sku is not null and length(trim(sku)) > 0;
create unique index commercial_products_barcode_uq
  on public.commercial_products(organization_id, barcode) where barcode is not null and length(trim(barcode)) > 0;
create index commercial_products_org_name_idx
  on public.commercial_products(organization_id, product_name);

create table public.commercial_warehouses (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  project_id uuid references public.projects(id) on delete restrict,
  warehouse_name text not null check (length(trim(warehouse_name)) between 1 and 120),
  code text,
  is_default boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (organization_id, id)
);
create unique index commercial_warehouses_name_uq
  on public.commercial_warehouses(organization_id, coalesce(project_id, '00000000-0000-0000-0000-000000000000'::uuid), lower(warehouse_name));
create index commercial_warehouses_project_idx
  on public.commercial_warehouses(organization_id, project_id, is_active);

create table public.commercial_stock_movements (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  project_id uuid references public.projects(id) on delete restrict,
  product_id uuid not null,
  warehouse_id uuid not null,
  movement_type text not null check (movement_type in ('opening','purchase','sale','adjustment_in','adjustment_out','customer_return','supplier_return')),
  quantity numeric(14,3) not null check (quantity > 0),
  unit_cost numeric(14,2) not null check (unit_cost >= 0),
  movement_date timestamptz not null default now(),
  reference text,
  notes text,
  request_id uuid not null,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique (organization_id, request_id),
  constraint commercial_stock_product_org_fk
    foreign key (organization_id, product_id)
    references public.commercial_products(organization_id, id)
    on delete restrict,
  constraint commercial_stock_warehouse_org_fk
    foreign key (organization_id, warehouse_id)
    references public.commercial_warehouses(organization_id, id)
    on delete restrict
);
create index commercial_stock_movements_lookup_idx
  on public.commercial_stock_movements(organization_id, product_id, warehouse_id, movement_date, created_at);

alter table public.commercial_product_categories enable row level security;
alter table public.commercial_products enable row level security;
alter table public.commercial_warehouses enable row level security;
alter table public.commercial_stock_movements enable row level security;

create policy commercial_categories_read on public.commercial_product_categories
for select to authenticated
using (organization_id = (select private.current_organization_id())
  and (select private.has_active_financial_access(organization_id)));
create policy commercial_categories_insert on public.commercial_product_categories
for insert to authenticated
with check (organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator'])));
create policy commercial_categories_update on public.commercial_product_categories
for update to authenticated
using (organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator'])))
with check (organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator'])));

create policy commercial_products_read on public.commercial_products
for select to authenticated
using (organization_id = (select private.current_organization_id())
  and (select private.has_active_financial_access(organization_id)));
create policy commercial_products_insert on public.commercial_products
for insert to authenticated
with check (organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator'])));
create policy commercial_products_update on public.commercial_products
for update to authenticated
using (organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator'])))
with check (organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator'])));

create policy commercial_warehouses_read on public.commercial_warehouses
for select to authenticated
using (organization_id = (select private.current_organization_id())
  and (select private.has_active_financial_access(organization_id)));
create policy commercial_warehouses_insert on public.commercial_warehouses
for insert to authenticated
with check (organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator'])));
create policy commercial_warehouses_update on public.commercial_warehouses
for update to authenticated
using (organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator'])))
with check (organization_id = (select private.current_organization_id())
  and (select private.has_financial_role(organization_id, array['organization_owner','accountant','operator'])));

create policy commercial_stock_movements_read on public.commercial_stock_movements
for select to authenticated
using (organization_id = (select private.current_organization_id())
  and (select private.has_active_financial_access(organization_id)));

grant select, insert, update on public.commercial_product_categories to authenticated;
grant select, insert, update on public.commercial_products to authenticated;
grant select, insert, update on public.commercial_warehouses to authenticated;
grant select on public.commercial_stock_movements to authenticated;
revoke insert, update, delete on public.commercial_stock_movements from anon, authenticated;

create or replace view public.commercial_stock_balances
with (security_invoker = true)
as
select
  m.organization_id,
  m.project_id,
  m.product_id,
  p.product_name,
  p.sku,
  p.barcode,
  p.base_unit,
  p.reorder_level,
  m.warehouse_id,
  w.warehouse_name,
  sum(case when m.movement_type in ('opening','purchase','adjustment_in','customer_return')
    then m.quantity else -m.quantity end) as on_hand,
  sum(case when m.movement_type in ('opening','purchase','adjustment_in','customer_return')
    then m.quantity * m.unit_cost else -m.quantity * m.unit_cost end) as stock_value,
  case when sum(case when m.movement_type in ('opening','purchase','adjustment_in','customer_return')
    then m.quantity else -m.quantity end) > 0
    then sum(case when m.movement_type in ('opening','purchase','adjustment_in','customer_return')
      then m.quantity * m.unit_cost else -m.quantity * m.unit_cost end)
      / sum(case when m.movement_type in ('opening','purchase','adjustment_in','customer_return')
        then m.quantity else -m.quantity end)
    else 0 end as average_cost
from public.commercial_stock_movements m
join public.commercial_products p on p.id = m.product_id and p.organization_id = m.organization_id
join public.commercial_warehouses w on w.id = m.warehouse_id and w.organization_id = m.organization_id
group by m.organization_id, m.project_id, m.product_id, p.product_name, p.sku, p.barcode,
  p.base_unit, p.reorder_level, m.warehouse_id, w.warehouse_name;

grant select on public.commercial_stock_balances to authenticated;

create or replace function private.record_commercial_stock_movement(
  p_product_id uuid,
  p_warehouse_id uuid,
  p_project_id uuid,
  p_movement_type text,
  p_quantity numeric,
  p_unit_cost numeric,
  p_movement_date timestamptz,
  p_reference text,
  p_notes text,
  p_request_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public, private, pg_temp
as $function$
declare
  v_org_id uuid := private.current_organization_id();
  v_user_id uuid := auth.uid();
  v_existing_id uuid;
  v_product_active boolean;
  v_track_stock boolean;
  v_warehouse_project uuid;
  v_project_type text;
  v_project_status text;
  v_on_hand numeric(14,3);
  v_stock_value numeric(16,2);
  v_unit_cost numeric(14,2);
  v_is_out boolean;
begin
  if v_user_id is null or v_org_id is null then
    raise exception 'Authentication and active organization are required' using errcode = '28000';
  end if;
  if not private.has_financial_role(v_org_id, array['organization_owner','accountant','operator']) then
    raise exception 'Insufficient permission to record stock movements' using errcode = '42501';
  end if;
  if p_request_id is null or p_product_id is null or p_warehouse_id is null
     or p_quantity is null or p_quantity <= 0
     or p_unit_cost is null or p_unit_cost < 0
     or p_movement_type not in ('opening','purchase','sale','adjustment_in','adjustment_out','customer_return','supplier_return') then
    raise exception 'Invalid stock movement details' using errcode = '22023';
  end if;

  select id into v_existing_id
  from public.commercial_stock_movements
  where organization_id = v_org_id and request_id = p_request_id;
  if v_existing_id is not null then return v_existing_id; end if;

  perform pg_advisory_xact_lock(hashtextextended(p_product_id::text || ':' || p_warehouse_id::text, 0));

  select is_active, track_stock into v_product_active, v_track_stock
  from public.commercial_products
  where id = p_product_id and organization_id = v_org_id;
  if not found or not v_product_active or not v_track_stock then
    raise exception 'Product is unavailable or stock tracking is disabled' using errcode = '22023';
  end if;

  select project_id into v_warehouse_project
  from public.commercial_warehouses
  where id = p_warehouse_id and organization_id = v_org_id and is_active = true;
  if not found or v_warehouse_project is distinct from p_project_id then
    raise exception 'Warehouse does not match the selected project scope' using errcode = '23514';
  end if;

  if p_project_id is not null then
    select project_type, status into v_project_type, v_project_status
    from public.projects
    where id = p_project_id and organization_id = v_org_id;
    if not found or v_project_type <> 'commercial' or v_project_status <> 'active' then
      raise exception 'Stock movements are allowed only for active commercial projects' using errcode = '23514';
    end if;
  end if;

  select
    coalesce(sum(case when movement_type in ('opening','purchase','adjustment_in','customer_return')
      then quantity else -quantity end), 0),
    coalesce(sum(case when movement_type in ('opening','purchase','adjustment_in','customer_return')
      then quantity * unit_cost else -quantity * unit_cost end), 0)
  into v_on_hand, v_stock_value
  from public.commercial_stock_movements
  where organization_id = v_org_id and product_id = p_product_id and warehouse_id = p_warehouse_id;

  v_is_out := p_movement_type in ('sale','adjustment_out','supplier_return');
  if v_is_out then
    if v_on_hand < p_quantity then
      raise exception 'Insufficient stock. Available: %, requested: %', v_on_hand, p_quantity using errcode = '23514';
    end if;
    v_unit_cost := case when v_on_hand > 0 then greatest(0, v_stock_value / v_on_hand) else 0 end;
  else
    v_unit_cost := p_unit_cost;
  end if;

  insert into public.commercial_stock_movements(
    organization_id, project_id, product_id, warehouse_id, movement_type,
    quantity, unit_cost, movement_date, reference, notes, request_id, created_by
  ) values (
    v_org_id, p_project_id, p_product_id, p_warehouse_id, p_movement_type,
    p_quantity, v_unit_cost, coalesce(p_movement_date, now()), nullif(trim(p_reference), ''),
    nullif(trim(p_notes), ''), p_request_id, v_user_id
  )
  returning id into v_existing_id;
  return v_existing_id;
exception when unique_violation then
  select id into v_existing_id
  from public.commercial_stock_movements
  where organization_id = private.current_organization_id() and request_id = p_request_id;
  if v_existing_id is not null then return v_existing_id; end if;
  raise;
end;
$function$;

create or replace function public.record_commercial_stock_movement(
  p_product_id uuid,
  p_warehouse_id uuid,
  p_project_id uuid,
  p_movement_type text,
  p_quantity numeric,
  p_unit_cost numeric,
  p_movement_date timestamptz,
  p_reference text,
  p_notes text,
  p_request_id uuid
)
returns uuid
language sql
security invoker
set search_path = public, private, pg_temp
as $function$
  select private.record_commercial_stock_movement(
    p_product_id, p_warehouse_id, p_project_id, p_movement_type,
    p_quantity, p_unit_cost, p_movement_date, p_reference, p_notes, p_request_id
  );
$function$;

revoke all on function private.record_commercial_stock_movement(uuid,uuid,uuid,text,numeric,numeric,timestamptz,text,text,uuid) from public, anon;
grant execute on function private.record_commercial_stock_movement(uuid,uuid,uuid,text,numeric,numeric,timestamptz,text,text,uuid) to authenticated;
revoke all on function public.record_commercial_stock_movement(uuid,uuid,uuid,text,numeric,numeric,timestamptz,text,text,uuid) from public, anon;
grant execute on function public.record_commercial_stock_movement(uuid,uuid,uuid,text,numeric,numeric,timestamptz,text,text,uuid) to authenticated;

commit;