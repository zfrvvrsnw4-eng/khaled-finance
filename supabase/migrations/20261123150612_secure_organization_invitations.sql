-- Secure, email-bound organization invitations. No direct membership DML is exposed to clients.
begin;

create table if not exists public.organization_invitations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  invite_email text not null check (invite_email = lower(trim(invite_email))),
  role text not null check (role in ('accountant','operator','viewer')),
  invited_by uuid not null references auth.users(id) on delete restrict,
  expires_at timestamptz not null default (now() + interval '7 days'),
  accepted_at timestamptz,
  accepted_by uuid references auth.users(id) on delete restrict,
  revoked_at timestamptz,
  created_at timestamptz not null default now(),
  check (expires_at > created_at),
  check ((accepted_at is null) = (accepted_by is null))
);

create unique index if not exists organization_invitations_one_pending_email
  on public.organization_invitations(organization_id, invite_email)
  where accepted_at is null and revoked_at is null;
create index if not exists organization_invitations_email_expiry_idx
  on public.organization_invitations(invite_email, expires_at)
  where accepted_at is null and revoked_at is null;

alter table public.organization_invitations enable row level security;

drop policy if exists organization_invitations_read_owner_or_invitee on public.organization_invitations;
create policy organization_invitations_read_owner_or_invitee
on public.organization_invitations
for select to authenticated
using (
  private.has_org_role(organization_id, array['organization_owner'])
  or private.is_platform_admin()
  or (
    invite_email = lower(coalesce((select auth.jwt()->>'email'), ''))
    and accepted_at is null
    and revoked_at is null
    and expires_at > now()
  )
);

-- Membership writes must go through verified invitation acceptance, never direct client table writes.
drop policy if exists org_members_insert_owner_or_admin on public.organization_members;
drop policy if exists org_members_update_owner_or_admin on public.organization_members;
drop policy if exists org_members_delete_owner_or_admin on public.organization_members;

create or replace function public.create_organization_invitation(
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
      and lower(u.email)=v_email and om.status='active'
  ) then
    raise exception 'This user is already an active organization member' using errcode = '23505';
  end if;

  insert into public.organization_invitations(
    organization_id, invite_email, role, invited_by, expires_at, accepted_at, accepted_by, revoked_at, created_at
  ) values (
    p_organization_id, v_email, p_role, v_user_id, now()+interval '7 days', null, null, null, now()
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

create or replace function public.accept_organization_invitation(p_invitation_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_email text;
  v_confirmed_at timestamptz;
  v_invitation public.organization_invitations%rowtype;
  v_org_status text;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select lower(email), email_confirmed_at into v_email, v_confirmed_at
  from auth.users where id=v_user_id;
  if v_email is null or v_confirmed_at is null then
    raise exception 'Email verification required' using errcode = '28000';
  end if;

  select * into v_invitation
  from public.organization_invitations
  where id=p_invitation_id
  for update;
  if not found
     or v_invitation.invite_email <> v_email
     or v_invitation.accepted_at is not null
     or v_invitation.revoked_at is not null
     or v_invitation.expires_at <= now() then
    raise exception 'Invitation is invalid, expired, or not addressed to this account' using errcode = '22023';
  end if;

  select status into v_org_status from public.organizations where id=v_invitation.organization_id;
  if v_org_status is distinct from 'active' then
    raise exception 'Organization is not active' using errcode = '55000';
  end if;
  if exists (
    select 1 from public.organization_members
    where organization_id=v_invitation.organization_id and user_id=v_user_id
  ) then
    raise exception 'This account already has a membership in the organization' using errcode = '23505';
  end if;

  insert into public.organization_members(organization_id,user_id,role,status)
  values (v_invitation.organization_id,v_user_id,v_invitation.role,'active');

  update public.organization_invitations
  set accepted_at=now(), accepted_by=v_user_id
  where id=v_invitation.id;

  return v_invitation.organization_id;
end;
$$;

create or replace function public.revoke_organization_invitation(p_invitation_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_org_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select organization_id into v_org_id
  from public.organization_invitations
  where id=p_invitation_id and accepted_at is null and revoked_at is null
  for update;
  if v_org_id is null then return false; end if;
  if not private.has_org_role(v_org_id, array['organization_owner']) then
    raise exception 'Organization owner permission required' using errcode = '42501';
  end if;
  update public.organization_invitations set revoked_at=now() where id=p_invitation_id;
  return true;
end;
$$;

revoke all on function public.create_organization_invitation(uuid,text,text) from public, anon;
revoke all on function public.accept_organization_invitation(uuid) from public, anon;
revoke all on function public.revoke_organization_invitation(uuid) from public, anon;
grant execute on function public.create_organization_invitation(uuid,text,text) to authenticated;
grant execute on function public.accept_organization_invitation(uuid) to authenticated;
grant execute on function public.revoke_organization_invitation(uuid) to authenticated;

commit;
