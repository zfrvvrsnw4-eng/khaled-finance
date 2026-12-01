begin;
alter function public.current_user_role() set schema private;
alter function private.current_user_role() security definer;
alter function private.current_user_role() set search_path = public, private, pg_temp;
revoke all on function private.current_user_role() from public, anon;
grant execute on function private.current_user_role() to authenticated, service_role;

create or replace function public.current_user_role()
returns text
language sql
stable
security invoker
set search_path = public, private, pg_temp
as $$ select private.current_user_role(); $$;
revoke all on function public.current_user_role() from public, anon;
grant execute on function public.current_user_role() to authenticated, service_role;
commit;