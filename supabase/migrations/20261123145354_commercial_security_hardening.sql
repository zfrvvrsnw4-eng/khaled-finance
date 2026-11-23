begin;
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;
create or replace function private.is_platform_admin()
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists (select 1 from public.platform_admins pa where pa.user_id = (select auth.uid())); $$;
create or replace function private.has_active_org_membership(p_organization_id uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists (select 1 from public.organization_members om where om.organization_id = p_organization_id and om.user_id = (select auth.uid()) and om.status = 'active'); $$;
create or replace function private.has_org_role(p_organization_id uuid, p_roles text[])
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists (select 1 from public.organization_members om where om.organization_id = p_organization_id and om.user_id = (select auth.uid()) and om.status = 'active' and om.role = any(p_roles)); $$;
revoke all on function private.is_platform_admin() from public, anon;
revoke all on function private.has_active_org_membership(uuid) from public, anon;
revoke all on function private.has_org_role(uuid,text[]) from public, anon;
grant execute on function private.is_platform_admin() to authenticated;
grant execute on function private.has_active_org_membership(uuid) to authenticated;
grant execute on function private.has_org_role(uuid,text[]) to authenticated;
drop policy if exists organizations_read_member_or_admin on public.organizations;
create policy organizations_read_member_or_admin on public.organizations for select to authenticated using (private.has_active_org_membership(id) or private.is_platform_admin());
drop policy if exists organizations_update_owner_or_admin on public.organizations;
create policy organizations_update_owner_or_admin on public.organizations for update to authenticated using (private.has_org_role(id, array['organization_owner']) or private.is_platform_admin()) with check (private.has_org_role(id, array['organization_owner']) or private.is_platform_admin());
drop policy if exists org_members_read_member_or_admin on public.organization_members;
create policy org_members_read_member_or_admin on public.organization_members for select to authenticated using (user_id = (select auth.uid()) or private.has_org_role(organization_id, array['organization_owner']) or private.is_platform_admin());
drop policy if exists org_members_manage_owner_or_admin on public.organization_members;
create policy org_members_insert_owner_or_admin on public.organization_members for insert to authenticated with check (private.has_org_role(organization_id, array['organization_owner']) or private.is_platform_admin());
create policy org_members_update_owner_or_admin on public.organization_members for update to authenticated using (private.has_org_role(organization_id, array['organization_owner']) or private.is_platform_admin()) with check (private.has_org_role(organization_id, array['organization_owner']) or private.is_platform_admin());
create policy org_members_delete_owner_or_admin on public.organization_members for delete to authenticated using (private.has_org_role(organization_id, array['organization_owner']) or private.is_platform_admin());
drop policy if exists subscriptions_read_member_or_admin on public.subscriptions;
create policy subscriptions_read_member_or_admin on public.subscriptions for select to authenticated using (private.has_active_org_membership(organization_id) or private.is_platform_admin());
drop policy if exists subscriptions_admin_manage on public.subscriptions;
create policy subscriptions_admin_insert on public.subscriptions for insert to authenticated with check (private.is_platform_admin());
create policy subscriptions_admin_update on public.subscriptions for update to authenticated using (private.is_platform_admin()) with check (private.is_platform_admin());
create policy subscriptions_admin_delete on public.subscriptions for delete to authenticated using (private.is_platform_admin());
drop policy if exists settings_read_member_or_admin on public.organization_settings;
create policy settings_read_member_or_admin on public.organization_settings for select to authenticated using (private.has_active_org_membership(organization_id) or private.is_platform_admin());
drop policy if exists settings_update_owner_or_admin on public.organization_settings;
create policy settings_update_owner_or_admin_update on public.organization_settings for update to authenticated using (private.has_org_role(organization_id, array['organization_owner']) or private.is_platform_admin()) with check (private.has_org_role(organization_id, array['organization_owner']) or private.is_platform_admin());
drop policy if exists plans_read_active_or_admin on public.subscription_plans;
create policy plans_read_active_or_admin on public.subscription_plans for select to authenticated using (active or private.is_platform_admin());
drop policy if exists billing_events_admin_only on public.billing_events;
create policy billing_events_admin_only on public.billing_events for select to authenticated using (private.is_platform_admin());
drop policy if exists platform_audit_admin_read on public.platform_audit_logs;
create policy platform_audit_admin_read on public.platform_audit_logs for select to authenticated using (private.is_platform_admin());
drop function if exists public.is_platform_admin();
drop function if exists public.has_active_org_membership(uuid);
drop function if exists public.has_org_role(uuid,text[]);
create index if not exists billing_events_organization_id_idx on public.billing_events(organization_id);
create index if not exists platform_audit_logs_actor_user_id_idx on public.platform_audit_logs(actor_user_id);
create index if not exists subscriptions_plan_id_idx on public.subscriptions(plan_id);
commit;