BEGIN;

-- Mizan Doc no longer exposes general commercial inventory, products,
-- warehouses, or stock movements. Preserve historical tables and data,
-- but remove client-role access until a separately approved product scope.
REVOKE ALL PRIVILEGES ON TABLE
  public.commercial_product_categories,
  public.commercial_products,
  public.commercial_warehouses,
  public.commercial_stock_movements,
  public.commercial_stock_balances
FROM PUBLIC, anon, authenticated;

REVOKE ALL PRIVILEGES ON FUNCTION public.record_commercial_stock_movement(
  uuid, uuid, uuid, text, numeric, numeric, timestamptz, text, text, uuid
) FROM PUBLIC, anon, authenticated;

REVOKE ALL PRIVILEGES ON FUNCTION private.record_commercial_stock_movement(
  uuid, uuid, uuid, text, numeric, numeric, timestamptz, text, text, uuid
) FROM PUBLIC, anon, authenticated;

COMMIT;
