REVOKE ALL ON FUNCTION public.close_project_with_automatic_payouts(uuid,uuid,date,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_project_with_automatic_payouts(uuid,uuid,date,text,uuid) TO authenticated;
REVOKE ALL ON FUNCTION private.close_project_with_automatic_payouts(uuid,uuid,date,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.close_project_with_automatic_payouts(uuid,uuid,date,text,uuid) TO authenticated;
