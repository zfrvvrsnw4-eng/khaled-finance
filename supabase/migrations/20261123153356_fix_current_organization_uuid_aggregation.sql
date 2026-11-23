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
    if private.has_active_org_membership(v_requested) then return v_requested; end if;
    return null;
  end if;
  select (array_agg(organization_id))[1]
  into v_org_id
  from public.organization_members
  where user_id = auth.uid() and status = 'active'
  having count(*) = 1;
  return v_org_id;
end;
$$;
revoke all on function private.current_organization_id() from public,anon;
grant execute on function private.current_organization_id() to authenticated;