# Development real-estate trigger and tenant relationship review

Date: 2026-12-01  
Branch: `commercial-v2`  
Development Supabase project: `buvaukrdvsxvfynwyoku`  
Production Supabase project: `vfjplrmaduoxhgpcwtsr`

## Scope and safety

Read-only catalog and function-definition review of the Development reservation, unit-sale, receipt, installment, refund, and cancellation paths. This continues the 2026-12-01 tenant-isolation review.

- No manual SQL regression or browser tests were run, in accordance with the owner's continuation instruction.
- No database writes, DDL, DML, migration application, migration repair, or test-fixture creation were performed.
- Production was not queried or modified in this review.
- PR #1 remains Draft and unmerged.

## Finding

The suspected cross-organization reservation-to-sale association is not demonstrated in the current Development schema. The relevant composite foreign keys are present and validated, and the before-insert organization assignment trigger resolves and checks the organization of referenced parent records before writing.

This is a catalog/source review, not proof from a fresh two-organization negative test. The trigger functions should still receive explicit tenant checks as defense in depth.

## Verified Development relationship constraints

All constraints listed below were present with `convalidated = true` at review time:

- `project_units(organization_id, project_id)` references `projects(organization_id, id)`.
- `unit_reservations(organization_id, unit_id)` references `project_units(organization_id, id)`.
- `unit_sales(organization_id, unit_id)` references `project_units(organization_id, id)`.
- `unit_sale_reservation_links` references both `unit_sales` and `unit_reservations` using `(organization_id, id)`; `sale_id` is unique.
- Reservation deposits reference the same-organization reservation, cash account, liability account, and transaction.
- Deposit applications reference the same-organization deposit, sale, receipt, and transaction.
- Sale receipts reference the same-organization sale, cash account, and transaction.
- Sale refunds reference the same-organization sale, receipt, account, transaction, and reversal journal entry; receipt is unique.
- Installments reference the same-organization sale.
- Installment allocations reference the same-organization installment and receipt.
- Sale cancellations reference the same-organization sale; sale is unique.

These constraints prevent a row in one organization from referencing a parent row in another organization, even where the foreign key also has a legacy single-column counterpart.

## Organization assignment and write authorization

`private.assign_financial_organization_id()` is attached as a BEFORE trigger to the relevant real-estate and financial records. For units, reservations, sales, receipts, deposits, and related records, it resolves referenced parents, rejects missing or mismatched organization scopes, verifies the active organization role, and assigns `NEW.organization_id`.

For `unit_sales`, the organization-assignment trigger runs before the after-insert reservation-conversion trigger. For `unit_sale_receipts`, organization assignment and the before-insert receipt validation run before the after-insert installment allocator.

The tenant-aware `private.current_user_role()` resolves the active organization from request context and maps only the authenticated user's active membership in that organization. The receipt/refund RPC implementations also call `private.require_financial_record_org()` to reject records outside the active organization.

## Trigger review and defense-in-depth work

### Reservation-to-sale conversion

`public.convert_active_reservations_on_unit_sale()` is SECURITY DEFINER. It finds the active reservation by `unit_id`, transfers net deposit value into the sale, updates the reservation, and creates the sale-reservation link. It does not explicitly compare `NEW.organization_id` with the selected reservation and unit organization in its function body.

The current Development path is protected by the preceding organization-assignment trigger and validated composite foreign keys: the sale's unit, reservation's unit, and link's sale/reservation must all belong to the same organization. Add explicit checks in a future reviewed change for clarity and resilience:
- require the selected reservation and unit organization IDs to equal `NEW.organization_id`;
- qualify reservation/deposit/application/account/receipt lookups by the expected organization where practical;
- fail closed if the reservation/unit/sale relationship is inconsistent.

### Receipt installment allocation

`public.allocate_unit_receipt_to_installments()` is SECURITY DEFINER and allocates by `sale_id` without explicit organization predicates. Its current Development write path is constrained by the receipt RPC's organization checks, organization-assignment trigger, and validated composite foreign keys from receipts/installments/allocations. Add an explicit organization match between `NEW`, the sale, and each installment/allocation in a future reviewed change.

### Refund and cancellation paths

The inspected sale-refund and sale-cancellation implementations resolve the target receipt/sale through `private.require_financial_record_org()` or `private.require_current_organization()`, scope idempotency lookups to the current organization, and preserve reversals/audit history. Their linked rows also have validated composite organization foreign keys.

## Decision and release boundary

- No cross-organization link was found in the inspected Development constraints or current conversion write path.
- The absence of explicit tenant predicates inside the two SECURITY DEFINER trigger bodies remains a defense-in-depth improvement, not a confirmed exploit.
- Do not patch only the Production triggers. Production has a different legacy schema and still requires organization mapping, tenant-aware membership authorization, and a complete forward-only migration/rehearsal plan.
- Keep all migration application and migration-history repair frozen until the exact-version reconciliation is complete.
- Do not merge PR #1 or change Production without explicit owner approval.
