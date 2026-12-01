-- Keep subscription payment-order lookups indexed and avoid per-row auth.uid() initplans.
begin;

create index if not exists subscription_payment_orders_created_by_idx
  on public.subscription_payment_orders (created_by);

create index if not exists subscription_payment_orders_plan_id_idx
  on public.subscription_payment_orders (plan_id);

drop policy if exists subscription_payment_orders_owner_read
  on public.subscription_payment_orders;

create policy subscription_payment_orders_owner_read
on public.subscription_payment_orders
for select to authenticated
using (
  exists (
    select 1
    from public.organization_members m
    where m.organization_id = subscription_payment_orders.organization_id
      and m.user_id = (select auth.uid())
      and m.role = 'organization_owner'
      and m.status = 'active'
  )
);

commit;
