begin;
revoke all on function public.current_user_role() from public, anon, authenticated;
grant execute on function public.current_user_role() to service_role;
commit;