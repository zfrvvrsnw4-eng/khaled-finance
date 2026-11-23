begin;

create or replace function private.is_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = public, private, pg_temp
as $$
  select exists (
    select 1 from public.platform_admins pa
    where pa.user_id=(select auth.uid())
      and pa.role in ('owner','support')
  );
$$;

create or replace function private.is_platform_owner()
returns boolean
language sql
stable
security definer
set search_path = public, private, pg_temp
as $$
  select exists (
    select 1 from public.platform_admins pa
    where pa.user_id=(select auth.uid())
      and pa.role='owner'
  );
$$;

revoke all on function private.is_platform_admin() from public,anon;
revoke all on function private.is_platform_owner() from public,anon;
grant execute on function private.is_platform_admin() to authenticated;
grant execute on function private.is_platform_owner() to authenticated;

drop policy if exists organizations_update_owner_or_admin on public.organizations;
create policy organizations_update_owner_or_platform_owner
on public.organizations
for update to authenticated
using (private.has_org_role(id,array['organization_owner']) or private.is_platform_owner())
with check (private.has_org_role(id,array['organization_owner']) or private.is_platform_owner());

drop policy if exists subscriptions_admin_update on public.subscriptions;
create policy subscriptions_admin_update
on public.subscriptions
for update to authenticated
using (private.is_platform_owner())
with check (private.is_platform_owner());

drop policy if exists subscriptions_admin_insert on public.subscriptions;
create policy subscriptions_admin_insert
on public.subscriptions
for insert to authenticated
with check (private.is_platform_owner());

drop policy if exists subscriptions_admin_delete on public.subscriptions;
create policy subscriptions_admin_delete
on public.subscriptions
for delete to authenticated
using (private.is_platform_owner());

drop policy if exists settings_update_owner_or_admin_update on public.organization_settings;
create policy settings_update_owner_or_platform_owner
on public.organization_settings
for update to authenticated
using (private.has_org_role(organization_id,array['organization_owner']) or private.is_platform_owner())
with check (private.has_org_role(organization_id,array['organization_owner']) or private.is_platform_owner());

drop policy if exists billing_events_admin_only on public.billing_events;
create policy billing_events_platform_owner_only
on public.billing_events
for select to authenticated
using (private.is_platform_owner());

drop policy if exists platform_audit_admin_read on public.platform_audit_logs;
create policy platform_audit_owner_only
on public.platform_audit_logs
for select to authenticated
using (private.is_platform_owner());

commit;