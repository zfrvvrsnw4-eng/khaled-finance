-- Pin the search_path for privileged routines that intentionally expose
-- authenticated RPC endpoints. Authorization checks remain inside each routine.
alter function public.cancel_transaction(uuid,text)
  set search_path = pg_catalog, public, pg_temp;
alter function public.current_user_role()
  set search_path = pg_catalog, public, pg_temp;
alter function public.edit_transaction(uuid,text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,text,uuid)
  set search_path = pg_catalog, public, pg_temp;
alter function public.prepare_project_settlement_v2(uuid)
  set search_path = pg_catalog, public, pg_temp;
alter function public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,uuid)
  set search_path = pg_catalog, public, pg_temp;