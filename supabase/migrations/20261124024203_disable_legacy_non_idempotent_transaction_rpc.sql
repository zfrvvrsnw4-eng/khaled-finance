BEGIN;
-- Prevent direct use of the legacy transaction RPC that has no idempotency key.
-- The application uses the 9-argument overload with p_request_id.
-- The 9-argument SECURITY DEFINER implementation may still invoke the
-- 8-argument implementation internally as its owner; ordinary API roles may not.
REVOKE EXECUTE ON FUNCTION public.record_and_post_transaction(
  text, numeric, timestamptz, text, uuid, uuid, uuid, uuid
) FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION private.record_and_post_transaction(
  text, numeric, timestamptz, text, uuid, uuid, uuid, uuid
) FROM PUBLIC, anon, authenticated;

-- Keep the idempotent overload available to signed-in application users.
GRANT EXECUTE ON FUNCTION public.record_and_post_transaction(
  text, numeric, timestamptz, text, uuid, uuid, uuid, uuid, uuid
) TO authenticated;

GRANT EXECUTE ON FUNCTION private.record_and_post_transaction(
  text, numeric, timestamptz, text, uuid, uuid, uuid, uuid, uuid
) TO authenticated;
COMMIT;
