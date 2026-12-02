create or replace function public.admin_set_organization_status(
  p_organization_id uuid,
  p_status text,
  p_note text
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, private, pg_temp
as $function$
declare
  v_previous_status text;
begin
  if auth.uid() is null or not private.is_platform_owner() then
    raise exception 'Platform owner permission required' using errcode = '42501';
  end if;

  if p_status not in ('active', 'suspended') then
    raise exception 'Only active or suspended status can be set by this action' using errcode = '22023';
  end if;

  if length(trim(coalesce(p_note, ''))) not between 5 and 500 then
    raise exception 'A reason between 5 and 500 characters is required' using errcode = '22023';
  end if;

  select status into v_previous_status
  from public.organizations
  where id = p_organization_id
  for update;

  if not found then
    raise exception 'Organization not found' using errcode = 'P0002';
  end if;

  if v_previous_status = 'closed' then
    raise exception 'Closed organizations cannot be reactivated through this action' using errcode = '55000';
  end if;

  if v_previous_status = p_status then
    raise exception 'Organization already has the requested status' using errcode = '55000';
  end if;

  update public.organizations
  set status = p_status, updated_at = clock_timestamp()
  where id = p_organization_id;

  insert into public.platform_audit_logs
    (actor_user_id, action, target_type, target_id, metadata)
  values
    (auth.uid(), 'organization_status_changed', 'organization', p_organization_id,
     jsonb_build_object(
       'previous_status', v_previous_status,
       'new_status', p_status,
       'note', trim(p_note)
     ));

  return p_organization_id;
end;
$function$;

revoke all on function public.admin_set_organization_status(uuid, text, text) from public, anon;
grant execute on function public.admin_set_organization_status(uuid, text, text) to authenticated;
