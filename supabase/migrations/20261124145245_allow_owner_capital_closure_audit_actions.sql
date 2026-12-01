alter table public.transaction_audit_log
  drop constraint if exists transaction_audit_log_action_check;
alter table public.transaction_audit_log
  add constraint transaction_audit_log_action_check
  check (action = any (array[
    'edited'::text,
    'cancelled'::text,
    'settlement_payment_created'::text,
    'owner_closure_profit_paid'::text,
    'owner_capital_closure_profit_paid'::text,
    'owner_capital_closure_payment_reversed'::text
  ]));
