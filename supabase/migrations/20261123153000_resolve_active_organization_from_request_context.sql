begin;

create or replace function private.current_organization_id()
returns uuid
language plpgsql
stable
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_header text;
  v_requested uuid;
  v_org_id uuid;
begin
  if auth.uid() is null then return null; end if;
  begin
    v_header := nullif((current_setting('request.headers', true)::jsonb ->> 'x-organization-id'), '');
  exception when others then
    v_header := null;
  end;

  if v_header is not null then
    begin
      v_requested := v_header::uuid;
    exception when invalid_text_representation then
      return null;
    end;
    if private.has_active_org_membership(v_requested) then
      return v_requested;
    end if;
    return null;
  end if;

  select min(organization_id)
  into v_org_id
  from public.organization_members
  where user_id = auth.uid() and status = 'active'
  having count(*) = 1;
  return v_org_id;
end;
$$;

create or replace function public.current_user_role()
returns text
language plpgsql
stable
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_role text;
  v_org_id uuid;
begin
  v_org_id := private.current_organization_id();
  if v_org_id is null or auth.uid() is null then return ''; end if;

  select case om.role
    when 'organization_owner' then 'owner'
    when 'accountant' then 'operator'
    when 'operator' then 'operator'
    else ''
  end
  into v_role
  from public.organization_members om
  where om.organization_id = v_org_id
    and om.user_id = auth.uid()
    and om.status = 'active';

  return coalesce(v_role, '');
end;
$$;

revoke all on function private.current_organization_id() from public, anon;
grant execute on function private.current_organization_id() to authenticated;
revoke all on function public.current_user_role() from public, anon;
grant execute on function public.current_user_role() to authenticated;

commit;