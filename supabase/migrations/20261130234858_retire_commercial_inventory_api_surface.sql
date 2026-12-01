begin;

-- The inventory feature was removed from the commercial product surface.
-- Keep the historical schema intact, but close its client API so no client role
-- can read or mutate the retired inventory tables or invoke its stock RPCs.
revoke all privileges on table
  public.commercial_product_categories,
  public.commercial_products,
  public.commercial_warehouses,
  public.commercial_stock_movements,
  public.commercial_stock_balances
from public, anon, authenticated;

revoke all privileges on function public.record_commercial_stock_movement(
  uuid, uuid, uuid, text, numeric, numeric, timestamptz, text, text, uuid
) from public, anon, authenticated;

revoke all privileges on function private.record_commercial_stock_movement(
  uuid, uuid, uuid, text, numeric, numeric, timestamptz, text, text, uuid
) from public, anon, authenticated;

commit;
