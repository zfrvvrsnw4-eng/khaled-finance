BEGIN;

-- Restore the authenticated access expected by the commercial inventory UI.
-- RLS remains the authorization boundary: all writes are tenant-scoped and role-checked.
-- Stock movement rows remain read-only to clients and are inserted only through the guarded RPC.
GRANT SELECT, INSERT, UPDATE ON TABLE
  public.commercial_products,
  public.commercial_product_categories,
  public.commercial_warehouses
TO authenticated;

GRANT SELECT ON TABLE
  public.commercial_stock_movements,
  public.commercial_stock_balances
TO authenticated;

COMMIT;
