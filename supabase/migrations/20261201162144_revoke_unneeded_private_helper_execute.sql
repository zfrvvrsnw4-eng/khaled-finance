-- Restrict direct authenticated execution of private helpers that are not
-- direct targets of public RPC wrappers, RLS policies, or public views.
-- Public SECURITY INVOKER wrappers retain EXECUTE on their private entrypoints.
-- Trigger assignment continues to run through its SECURITY DEFINER trigger.
REVOKE EXECUTE ON FUNCTION private.assign_financial_organization_id() FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.current_organization_id() FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.current_organization_membership_role() FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.current_user_email() FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.has_active_financial_access(uuid) FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.has_active_org_membership(uuid) FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.has_financial_role(uuid, text[]) FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.has_org_role(uuid, text[]) FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.is_platform_admin() FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.is_platform_owner() FROM authenticated;
REVOKE EXECUTE ON FUNCTION private.require_current_organization() FROM authenticated;

DO $$
DECLARE
  v_unexpected integer;
BEGIN
  SELECT count(*) INTO v_unexpected
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'private'
    AND (
      (p.proname = 'assign_financial_organization_id' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'current_organization_id' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'current_organization_membership_role' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'current_user_email' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'has_active_financial_access' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'has_active_org_membership' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'has_financial_role' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'has_org_role' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'is_platform_admin' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'is_platform_owner' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      OR (p.proname = 'require_current_organization' AND has_function_privilege('authenticated', p.oid, 'EXECUTE'))
    );
  IF v_unexpected <> 0 THEN
    RAISE EXCEPTION 'Private helper EXECUTE revocation verification failed';
  END IF;

  IF NOT has_schema_privilege('authenticated', 'private', 'USAGE') THEN
    RAISE EXCEPTION 'Authenticated lost private schema USAGE required by public invoker RPC wrappers';
  END IF;

  IF NOT has_function_privilege('authenticated',
    'private.record_and_post_transaction(text,numeric,timestamp with time zone,text,uuid,uuid,uuid,uuid,uuid)'::regprocedure,
    'EXECUTE') THEN
    RAISE EXCEPTION 'Financial transaction RPC entrypoint lost required EXECUTE privilege';
  END IF;

  IF NOT has_function_privilege('authenticated',
    'private.record_unit_sale_receipt(uuid,uuid,numeric,timestamp with time zone,text,text,uuid)'::regprocedure,
    'EXECUTE') THEN
    RAISE EXCEPTION 'Real-estate receipt RPC entrypoint lost required EXECUTE privilege';
  END IF;

  IF NOT has_function_privilege('authenticated',
    'private.close_project_with_automatic_payouts(uuid,uuid,date,text,uuid)'::regprocedure,
    'EXECUTE') THEN
    RAISE EXCEPTION 'Project closeout RPC entrypoint lost required EXECUTE privilege';
  END IF;
END
$$;
