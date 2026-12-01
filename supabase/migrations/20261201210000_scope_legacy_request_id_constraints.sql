-- Replace legacy global request_id uniqueness with organization-scoped uniqueness.
-- All five request_id and organization_id columns are NOT NULL. Existing global
-- UNIQUE(request_id) constraints guarantee no duplicate pairs during transition.
ALTER TABLE public.project_cost_entries
  DROP CONSTRAINT project_cost_entries_request_id_key,
  ADD CONSTRAINT project_cost_entries_org_request_key UNIQUE (organization_id, request_id);

ALTER TABLE public.unit_reservation_deposit_refunds
  DROP CONSTRAINT unit_reservation_deposit_refunds_request_id_key,
  ADD CONSTRAINT unit_reservation_deposit_refunds_org_request_key UNIQUE (organization_id, request_id);

ALTER TABLE public.unit_reservation_deposits
  DROP CONSTRAINT unit_reservation_deposits_request_id_key,
  ADD CONSTRAINT unit_reservation_deposits_org_request_key UNIQUE (organization_id, request_id);

ALTER TABLE public.unit_sale_receipts
  DROP CONSTRAINT unit_sale_receipts_request_id_key,
  ADD CONSTRAINT unit_sale_receipts_org_request_key UNIQUE (organization_id, request_id);

ALTER TABLE public.unit_sale_refunds
  DROP CONSTRAINT unit_sale_refunds_request_id_key,
  ADD CONSTRAINT unit_sale_refunds_org_request_key UNIQUE (organization_id, request_id);
