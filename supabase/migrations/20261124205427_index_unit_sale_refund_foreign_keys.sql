CREATE INDEX IF NOT EXISTS unit_sale_refunds_org_sale_idx ON public.unit_sale_refunds(organization_id,sale_id);
CREATE INDEX IF NOT EXISTS unit_sale_refunds_org_receipt_idx ON public.unit_sale_refunds(organization_id,receipt_id);
CREATE INDEX IF NOT EXISTS unit_sale_refunds_org_account_idx ON public.unit_sale_refunds(organization_id,account_id);
CREATE INDEX IF NOT EXISTS unit_sale_refunds_org_transaction_idx ON public.unit_sale_refunds(organization_id,transaction_id);
CREATE INDEX IF NOT EXISTS unit_sale_refunds_org_reversal_entry_idx ON public.unit_sale_refunds(organization_id,reversal_journal_entry_id);
CREATE INDEX IF NOT EXISTS unit_sale_cancellations_org_sale_idx ON public.unit_sale_cancellations(organization_id,sale_id);
