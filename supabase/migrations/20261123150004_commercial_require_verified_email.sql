begin;

create or replace function public.create_customer_organization(
  p_legal_name text,
  p_display_name text
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_org_id uuid;
  v_trial_plan_id uuid;
  v_now timestamptz := clock_timestamp();
  v_email_confirmed_at timestamptz;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select u.email_confirmed_at into v_email_confirmed_at from auth.users u where u.id = v_user_id;
  if v_email_confirmed_at is null then
    raise exception 'Email verification required' using errcode = '28000';
  end if;
  if length(trim(coalesce(p_legal_name,''))) not between 2 and 200
     or length(trim(coalesce(p_display_name,''))) not between 2 and 120 then
    raise exception 'Invalid organization name' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.organization_members
    where user_id = v_user_id and role = 'organization_owner' and status = 'active'
  ) then
    raise exception 'An active owned organization already exists for this account' using errcode = '23505';
  end if;
  select id into v_trial_plan_id from public.subscription_plans where code = 'trial' and active = true;
  if v_trial_plan_id is null then raise exception 'Trial plan is not configured'; end if;
  insert into public.organizations(legal_name, display_name)
  values (trim(p_legal_name), trim(p_display_name)) returning id into v_org_id;
  insert into public.organization_members(organization_id, user_id, role, status)
  values (v_org_id, v_user_id, 'organization_owner', 'active');
  insert into public.organization_settings(organization_id) values (v_org_id);
  insert into public.subscriptions(organization_id, plan_id, status, trial_started_at, trial_ends_at)
  values (v_org_id, v_trial_plan_id, 'trialing', v_now, v_now + interval '14 days');
  return v_org_id;
end;
$$;
revoke all on function public.create_customer_organization(text,text) from public, anon;
grant execute on function public.create_customer_organization(text,text) to authenticated;

commit;
