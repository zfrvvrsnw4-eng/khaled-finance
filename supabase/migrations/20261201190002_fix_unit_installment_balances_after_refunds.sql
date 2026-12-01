-- Refunded sale receipts must no longer count as paid installment allocations.
-- Keep the view security-invoker so underlying tenant RLS policies remain enforced.
create or replace view public.unit_installment_balances
with (security_invoker = true)
as
select
  i.id as installment_id,
  i.sale_id,
  s.unit_id,
  u.project_id,
  u.unit_code,
  s.buyer_name,
  s.buyer_phone,
  i.installment_no,
  i.due_date,
  i.amount,
  coalesce(sum(a.amount) filter (where r.id is not null), 0)::numeric(18,2) as paid_amount,
  greatest(i.amount - coalesce(sum(a.amount) filter (where r.id is not null), 0), 0)::numeric(18,2) as remaining_amount,
  case
    when coalesce(sum(a.amount) filter (where r.id is not null), 0) >= i.amount then 'paid'::text
    when i.due_date < current_date then 'overdue'::text
    else 'scheduled'::text
  end as payment_status
from public.unit_installments i
join public.unit_sales s
  on s.id = i.sale_id
 and s.organization_id = i.organization_id
 and s.status = 'active'
join public.project_units u
  on u.id = s.unit_id
 and u.organization_id = s.organization_id
left join public.unit_installment_allocations a
  on a.installment_id = i.id
 and a.organization_id = i.organization_id
left join public.unit_sale_receipts r
  on r.id = a.receipt_id
 and r.organization_id = a.organization_id
 and r.sale_id = s.id
 and r.status = 'completed'
group by i.id, s.id, u.id;

grant select on public.unit_installment_balances to authenticated;
revoke all on public.unit_installment_balances from anon;
