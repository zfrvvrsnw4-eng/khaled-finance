begin;

alter function public.create_organization_invitation(uuid,text,text) set schema private;
alter function public.accept_organization_invitation(uuid) set schema private;
alter function public.revoke_organization_invitation(uuid) set schema private;

create or replace function private.create_organization_invitation(
  p_organization_id uuid,
  p_email text,
  p_role text
)
returns uuid
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_email text := lower(trim(coalesce(p_email,'')));
  v_invitation_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not private.has_org_role(p_organization_id, array['organization_owner']) then
    raise exception 'Organization owner permission required' using errcode = '42501';
  end if;
  if p_role not in ('accountant','operator','viewer') then
    raise exception 'Invalid invitation role' using errcode = '22023';
  end if;
  if length(v_email) > 254 or v_email !~* '^[A-Z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' then
    raise exception 'Invalid invitation email' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.organization_members om
    join auth.users u on u.id=om.user_id
    where om.organization_id=p_organization_id
      and lower(u.email)=v_email
  ) then
    raise exception 'This user already has a membership in the organization' using errcode = '23505';
  end if;

  insert into public.organization_invitations(
    organization_id, invite_email, role, invited_by, expires_at,
    accepted_at, accepted_by, revoked_at, created_at
  ) values (
    p_organization_id, v_email, p_role, v_user_id, now()+interval '7 days',
    null, null, null, now()
  )
  on conflict (organization_id, invite_email)
    where accepted_at is null and revoked_at is null
  do update set
    role=excluded.role,
    invited_by=excluded.invited_by,
    expires_at=excluded.expires_at,
    created_at=excluded.created_at
  returning id into v_invitation_id;

  return v_invitation_id;
end;
$$;

revoke all on function private.create_organization_invitation(uuid,text,text) from public,anon;
revoke all on function private.accept_organization_invitation(uuid) from public,anon;
revoke all on function private.revoke_organization_invitation(uuid) from public,anon;
grant execute on function private.create_organization_invitation(uuid,text,text) to authenticated;
grant execute on function private.accept_organization_invitation(uuid) to authenticated;
grant execute on function private.revoke_organization_invitation(uuid) to authenticated;

create or replace function public.create_organization_invitation(
  p_organization_id uuid,p_email text,p_role text
)
returns uuid language sql security invoker
set search_path = public, private, pg_temp
as $$ select private.create_organization_invitation(p_organization_id,p_email,p_role); $$;

create or replace function public.accept_organization_invitation(p_invitation_id uuid)
returns uuid language sql security invoker
set search_path = public, private, pg_temp
as $$ select private.accept_organization_invitation(p_invitation_id); $$;

create or replace function public.revoke_organization_invitation(p_invitation_id uuid)
returns boolean language sql security invoker
set search_path = public, private, pg_temp
as $$ select private.revoke_organization_invitation(p_invitation_id); $$;

revoke all on function public.create_organization_invitation(uuid,text,text) from public,anon;
revoke all on function public.accept_organization_invitation(uuid) from public,anon;
revoke all on function public.revoke_organization_invitation(uuid) from public,anon;
grant execute on function public.create_organization_invitation(uuid,text,text) to authenticated;
grant execute on function public.accept_organization_invitation(uuid) to authenticated;
grant execute on function public.revoke_organization_invitation(uuid) to authenticated;

commit;