-- Unified buyer/unit statement. The events view keeps non-cash reclassifications
-- distinct from actual cash receipts and refunds; the public statement omits
-- the separate reclassification row to avoid double-counting the applied deposit.
create or replace view public.unit_customer_statement_events
with (security_invoker = true)
as
select
  ('reservation:' || r.id::text)::text as event_id,
  'reservation_agreement'::text as source_type,
  r.id as source_id,
  u.project_id,
  u.id as unit_id,
  null::uuid as sale_id,
  r.id as reservation_id,
  r.reservation_date::timestamptz as event_date,
  'اتفاق حجز'::text as event_type,
  'memo'::text as direction,
  r.deposit_agreed::numeric(18,2) as amount,
  0::numeric(18,2) as paid_amount,
  r.deposit_agreed::numeric(18,2) as remaining_amount,
  coalesce(r.notes,'قيمة العربون المتفق عليها - ليست تحصيلاً')::text as description,
  null::text as account_name,
  r.status::text as status,
  r.customer_name::text as buyer_name,
  r.customer_phone::text as buyer_phone,
  u.unit_code::text as unit_code,
  null::integer as installment_no,
  null::date as due_date
from public.unit_reservations r
join public.project_units u on u.id = r.unit_id

union all
select
  ('deposit:' || d.id::text), 'reservation_deposit', d.id, u.project_id, u.id, null::uuid, r.id,
  d.receipt_date, 'تحصيل عربون حجز', 'in', d.amount::numeric(18,2), d.amount::numeric(18,2), 0::numeric(18,2),
  coalesce(d.notes,'تحصيل فعلي للعربون'), a.account_name, 'completed',
  r.customer_name, r.customer_phone, u.unit_code, null::integer, null::date
from public.unit_reservation_deposits d
join public.unit_reservations r on r.id=d.reservation_id
join public.project_units u on u.id=r.unit_id
left join public.accounts a on a.id=d.account_id

union all
select
  ('refund:' || f.id::text), 'reservation_refund', f.id, u.project_id, u.id, null::uuid, r.id,
  f.refund_date, 'رد عربون الحجز', 'out', f.amount::numeric(18,2), 0::numeric(18,2), f.amount::numeric(18,2),
  coalesce(f.notes,'رد نقدي للعربون'), a.account_name, 'completed',
  r.customer_name, r.customer_phone, u.unit_code, null::integer, null::date
from public.unit_reservation_deposit_refunds f
join public.unit_reservation_deposits d on d.id=f.deposit_id
join public.unit_reservations r on r.id=d.reservation_id
join public.project_units u on u.id=r.unit_id
left join public.accounts a on a.id=f.account_id

union all
select
  ('application:' || ap.id::text), 'reservation_application', ap.id, u.project_id, u.id, s.id, r.id,
  ap.created_at, 'تسوية العربون على عقد البيع', 'noncash', ap.amount::numeric(18,2), 0::numeric(18,2), 0::numeric(18,2),
  'إعادة تصنيف التزام العربون إلى دفعة على عقد البيع دون حركة نقدية جديدة', null::text, 'completed',
  s.buyer_name, s.buyer_phone, u.unit_code, null::integer, null::date
from public.unit_reservation_deposit_applications ap
join public.unit_sales s on s.id=ap.sale_id
join public.project_units u on u.id=s.unit_id
join public.unit_reservation_deposits d on d.id=ap.deposit_id
join public.unit_reservations r on r.id=d.reservation_id

union all
select
  ('sale:' || s.id::text), 'sale_contract', s.id, u.project_id, u.id, s.id, r.id,
  s.contract_date::timestamptz, 'عقد بيع وحدة', 'due', s.sale_price::numeric(18,2), 0::numeric(18,2),
  greatest(s.sale_price - coalesce(rc.collected,0),0)::numeric(18,2),
  coalesce(s.notes,'قيمة تعاقدية وليست تحصيلاً نقدياً'), null::text, s.status,
  s.buyer_name, s.buyer_phone, u.unit_code, null::integer, null::date
from public.unit_sales s
join public.project_units u on u.id=s.unit_id
left join lateral (
  select sum(x.amount) as collected
  from public.unit_sale_receipts x
  where x.sale_id=s.id and x.status='completed'
) rc on true
left join lateral (
  select rr.id
  from public.unit_reservation_deposit_applications aa
  join public.unit_reservation_deposits dd on dd.id=aa.deposit_id
  join public.unit_reservations rr on rr.id=dd.reservation_id
  where aa.sale_id=s.id
  limit 1
) r on true

union all
select
  ('sale_receipt:' || sr.id::text), 'sale_receipt', sr.id, u.project_id, u.id, s.id, null::uuid,
  sr.receipt_date,
  case when coalesce(sr.reference_number,'') like 'RESERVATION-%' then 'دفعة محولة من عربون الحجز' else 'تحصيل نقدي على عقد البيع' end,
  case when coalesce(sr.reference_number,'') like 'RESERVATION-%' then 'noncash' else 'in' end,
  sr.amount::numeric(18,2),
  case when coalesce(sr.reference_number,'') like 'RESERVATION-%' then 0 else sr.amount end::numeric(18,2),
  0::numeric(18,2), coalesce(sr.notes,'دفعة على عقد البيع'), a.account_name, sr.status,
  s.buyer_name, s.buyer_phone, u.unit_code, null::integer, null::date
from public.unit_sale_receipts sr
join public.unit_sales s on s.id=sr.sale_id
join public.project_units u on u.id=s.unit_id
left join public.accounts a on a.id=sr.account_id

union all
select
  ('installment:' || b.installment_id::text), 'installment_due', b.installment_id, b.project_id, b.unit_id, b.sale_id, null::uuid,
  b.due_date::timestamptz, 'قسط مستحق', 'due', b.amount::numeric(18,2), b.paid_amount::numeric(18,2),
  b.remaining_amount::numeric(18,2), coalesce('القسط رقم ' || b.installment_no::text,''), null::text, b.payment_status,
  b.buyer_name, b.buyer_phone, b.unit_code, b.installment_no, b.due_date
from public.unit_installment_balances b;

create or replace view public.unit_customer_statement
with (security_invoker = true)
as
select *
from public.unit_customer_statement_events
where source_type <> 'reservation_application'
  and (source_type <> 'sale_receipt' or status = 'completed');

grant select on public.unit_customer_statement_events to authenticated;
grant select on public.unit_customer_statement to authenticated;
revoke all on public.unit_customer_statement_events from anon;
revoke all on public.unit_customer_statement from anon;