-- Finish tenant-scoping request_id uniqueness for unit sale cancellation artifacts.
-- Both organization_id and request_id are NOT NULL; existing global unique
-- constraints guarantee no duplicate organization/request pairs at transition.
ALTER TABLE public.unit_reservation_deposit_application_reversals
  DROP CONSTRAINT unit_reservation_deposit_application_reversals_request_id_key,
  ADD CONSTRAINT unit_reservation_deposit_application_reversals_org_request_key UNIQUE (organization_id, request_id);

ALTER TABLE public.unit_sale_cancellations
  DROP CONSTRAINT unit_sale_cancellations_request_id_key,
  ADD CONSTRAINT unit_sale_cancellations_org_request_key UNIQUE (organization_id, request_id);
