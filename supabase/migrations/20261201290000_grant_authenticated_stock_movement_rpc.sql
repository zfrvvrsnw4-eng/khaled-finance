BEGIN;

-- Expose the guarded stock movement RPC to authenticated organization members.
-- The public wrapper remains SECURITY INVOKER; the private implementation is SECURITY DEFINER
-- and enforces active-organization membership and the owner/accountant/operator role allowlist.
GRANT EXECUTE ON FUNCTION private.record_commercial_stock_movement(
  uuid, uuid, uuid, text, numeric, numeric, timestamptz, text, text, uuid
) TO authenticated;

GRANT EXECUTE ON FUNCTION public.record_commercial_stock_movement(
  uuid, uuid, uuid, text, numeric, numeric, timestamptz, text, text, uuid
) TO authenticated;

COMMIT;
