ALTER TABLE public.settlement_payments
  ALTER COLUMN transaction_id SET NOT NULL,
  ALTER COLUMN journal_entry_id SET NOT NULL,
  ALTER COLUMN request_id SET NOT NULL;
