BEGIN;
-- Keep organization roles distinct in legacy guards.
-- Older operational RPCs intentionally allow owner/operator, not accountant.
create or replace function private.current_user_role()
returns text
language plpgsql
stable
security definer
set search_path to 'public', 'private', 'pg_temp'
as $function$
declare
  v_role text;
  v_org_id uuid;
begin
  v_org_id := private.current_organization_id();
  if v_org_id is null or auth.uid() is null then
    return '';
  end if;

  select case om.role
    when 'organization_owner' then 'owner'
    when 'accountant' then 'accountant'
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
$function$;
COMMIT;
