begin;
alter function public.create_customer_organization(text,text) set schema private;
alter function private.create_customer_organization(text,text) set search_path = public, private, pg_temp;
revoke all on function private.create_customer_organization(text,text) from public,anon;
grant execute on function private.create_customer_organization(text,text) to authenticated;
create or replace function public.create_customer_organization(p_legal_name text,p_display_name text)
returns uuid
language sql
security invoker
set search_path = public, private, pg_temp
as $$ select private.create_customer_organization(p_legal_name,p_display_name); $$;
revoke all on function public.create_customer_organization(text,text) from public,anon;
grant execute on function public.create_customer_organization(text,text) to authenticated;
commit;