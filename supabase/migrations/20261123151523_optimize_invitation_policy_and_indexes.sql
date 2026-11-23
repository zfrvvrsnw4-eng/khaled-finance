begin;
create or replace function private.current_user_email()
returns text
language sql
stable
security definer
set search_path = auth, public, private, pg_temp
as $$
  select lower(u.email)
  from auth.users u
  where u.id=(select auth.uid());
$$;
revoke all on function private.current_user_email() from public,anon;
grant execute on function private.current_user_email() to authenticated;

drop policy if exists organization_invitations_read_owner_or_invitee on public.organization_invitations;
create policy organization_invitations_read_owner_or_invitee
on public.organization_invitations
for select to authenticated
using (
  private.has_org_role(organization_id,array['organization_owner'])
  or private.is_platform_admin()
  or (
    invite_email=(select private.current_user_email())
    and accepted_at is null
    and revoked_at is null
    and expires_at>now()
  )
);

create index if not exists organization_invitations_accepted_by_idx
  on public.organization_invitations(accepted_by);
create index if not exists organization_invitations_invited_by_idx
  on public.organization_invitations(invited_by);
commit;