ALTER TABLE public.project_closures ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.project_closure_payments ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.project_closures, public.project_closure_payments FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.project_closures, public.project_closure_payments TO authenticated;

ALTER FUNCTION public.close_project_after_reconciliation(uuid,uuid,date,text)
  SET search_path TO 'pg_catalog','public','pg_temp';
ALTER FUNCTION public.record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)
  SET search_path TO 'pg_catalog','public','pg_temp';
ALTER FUNCTION public.reverse_project_owner_closure_payment(uuid,text)
  SET search_path TO 'pg_catalog','public','pg_temp';

REVOKE ALL ON FUNCTION public.close_project_after_reconciliation(uuid,uuid,date,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.reverse_project_owner_closure_payment(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.close_project_after_reconciliation(uuid,uuid,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reverse_project_owner_closure_payment(uuid,text) TO authenticated;

REVOKE ALL ON FUNCTION public.reverse_transaction_journal(uuid,text) FROM PUBLIC,anon,authenticated;
