begin;

create or replace function private.enforce_member_plan_limit()
returns trigger language plpgsql security definer
set search_path = public, private, pg_temp as $$
declare v_limit integer; v_count bigint; v_has_subscription boolean;
begin
  if new.status <> 'active' then return new; end if;
  perform 1 from public.subscriptions where organization_id = new.organization_id for update;
  select exists(select 1 from public.subscriptions where organization_id = new.organization_id)
    into v_has_subscription;
  select coalesce((p.limits->>'users')::integer, 0) into v_limit
  from public.subscriptions s join public.subscription_plans p on p.id = s.plan_id
  where s.organization_id = new.organization_id
    and ((s.status = 'trialing' and s.trial_ends_at > now()) or (s.status = 'active' and s.current_period_end > now()) or (s.status = 'past_due' and s.current_period_end > now() - interval '7 days'))
  order by s.created_at desc, s.id desc limit 1;
  -- Organization bootstrap inserts its owner before creating the 14-day trial row.
  if coalesce(v_limit, 0) < 1 then
    if not v_has_subscription and new.role = 'organization_owner'
       and not exists(select 1 from public.organization_members where organization_id = new.organization_id) then
      return new;
    end if;
    raise exception 'A valid subscription is required to add organization members' using errcode = '23514';
  end if;
  select count(*) into v_count from public.organization_members
   where organization_id = new.organization_id and status = 'active'
     and (tg_op = 'INSERT' or id <> new.id);
  if v_count >= v_limit then raise exception 'User limit reached for your subscription plan (maximum % users)', v_limit using errcode = '23514'; end if;
  return new;
end; $$;

commit;
