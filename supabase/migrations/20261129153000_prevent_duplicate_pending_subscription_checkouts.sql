begin;
create unique index if not exists subscription_payment_orders_one_pending_per_org_idx
  on public.subscription_payment_orders (organization_id)
  where status = 'pending';
commit;