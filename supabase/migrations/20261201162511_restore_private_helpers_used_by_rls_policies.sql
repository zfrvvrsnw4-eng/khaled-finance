-- Restore EXECUTE grants for private helpers referenced directly by public
-- RLS policy expressions. Three internal helpers remain revoked because they
-- are only used inside SECURITY DEFINER routines or trigger execution.
GRANT EXECUTE ON FUNCTION private.current_organization_id() TO authenticated;
GRANT EXECUTE ON FUNCTION private.current_user_email() TO authenticated;
GRANT EXECUTE ON FUNCTION private.has_active_financial_access(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION private.has_active_org_membership(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION private.has_financial_role(uuid, text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION private.has_org_role(uuid, text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION private.is_platform_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION private.is_platform_owner() TO authenticated;

DO $$
BEGIN
 IF NOT has_function_privilege('authenticated','private.current_organization_id()'::regprocedure,'EXECUTE')
 OR NOT has_function_privilege('authenticated','private.has_financial_role(uuid,text[])'::regprocedure,'EXECUTE')
 OR NOT has_function_privilege('authenticated','private.has_active_financial_access(uuid)'::regprocedure,'EXECUTE')
 OR NOT has_function_privilege('authenticated','private.has_org_role(uuid,text[])'::regprocedure,'EXECUTE')
 OR NOT has_function_privilege('authenticated','private.is_platform_admin()'::regprocedure,'EXECUTE')
 OR NOT has_function_privilege('authenticated','private.is_platform_owner()'::regprocedure,'EXECUTE')
 OR NOT has_function_privilege('authenticated','private.has_active_org_membership(uuid)'::regprocedure,'EXECUTE')
 OR NOT has_function_privilege('authenticated','private.current_user_email()'::regprocedure,'EXECUTE') THEN
   RAISE EXCEPTION 'RLS helper EXECUTE grants are incomplete';
 END IF;
 IF has_function_privilege('authenticated','private.assign_financial_organization_id()'::regprocedure,'EXECUTE')
 OR has_function_privilege('authenticated','private.current_organization_membership_role()'::regprocedure,'EXECUTE')
 OR has_function_privilege('authenticated','private.require_current_organization()'::regprocedure,'EXECUTE') THEN
   RAISE EXCEPTION 'Unwrapped internal helper EXECUTE unexpectedly granted';
 END IF;
END $$;
