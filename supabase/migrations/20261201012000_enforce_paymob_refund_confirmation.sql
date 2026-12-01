-- Require provider evidence before an alert can be marked refunded.
alter table public.paymob_duplicate_charge_alerts
  add constraint paymob_duplicate_alert_refund_confirmation_check
  check (
    (status = 'refunded'
      and provider_refund_transaction_id is not null
      and length(trim(provider_refund_transaction_id)) between 1 and 100
      and refund_amount_minor between 1 and amount_minor
      and refund_confirmed_at is not null)
    or
    (status <> 'refunded'
      and provider_refund_transaction_id is null
      and refund_amount_minor is null
      and refund_confirmed_at is null)
  );