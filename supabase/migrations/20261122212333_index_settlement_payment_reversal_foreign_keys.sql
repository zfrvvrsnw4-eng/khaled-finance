CREATE INDEX IF NOT EXISTS idx_settlement_payments_reversal_entry_id
  ON public.settlement_payments(reversal_journal_entry_id);
CREATE INDEX IF NOT EXISTS idx_settlement_payments_reversed_by
  ON public.settlement_payments(reversed_by);
