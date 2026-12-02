grant insert on table public.platform_audit_logs to authenticated;

drop policy if exists platform_audit_owner_insert on public.platform_audit_logs;
create policy platform_audit_owner_insert
on public.platform_audit_logs
for insert
to authenticated
with check (private.is_platform_owner());

alter function public.admin_set_organization_status(uuid, text, text)
security invoker;

comment on function public.admin_set_organization_status(uuid, text, text)
is 'Platform-owner-only organization status control. Runs as invoker and relies on organization and platform audit RLS policies.';
