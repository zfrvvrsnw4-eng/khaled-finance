# Mizan Doc — Production Trigger Behavior Review (2026-12-01)

Status: READ-ONLY REVIEW / RELEASE BLOCKER REGISTER
Branch: commercial-v2
Production database: NOT MODIFIED
Development database: READ-ONLY INSPECTION

## Scope

Compared the live Production and Development definitions of:
- public.convert_active_reservations_on_unit_sale()
- public.allocate_unit_receipt_to_installments()
- public.protect_user_profile_role()

This review does not authorize or perform any Production DDL/DML.

## Findings

### 1) convert_active_reservations_on_unit_sale — material business-logic drift

Production and Development are not equivalent.

Production currently:
- Checks authenticated user and legacy public.current_user_role() in ('owner','operator').
- Finds an active reservation for NEW.unit_id.
- Does not verify that NEW.buyer_name matches the reservation customer_name.
- Computes deposit net of refunds, but does not subtract prior deposit applications net of application reversals.
- Transfers the remaining deposit into a sale receipt and posts a journal entry.
- Marks the reservation converted.
- Does not create the Development-side public.unit_sale_reservation_links row.
- Has no organization-specific guard in the trigger body and relies on legacy global role resolution and legacy relational constraints.

Development additionally:
- Requires normalized buyer_name to match normalized reservation customer_name; otherwise aborts conversion.
- Calculates previously applied amounts net of application reversals and avoids applying the same deposit twice.
- Inserts a unit_sale_reservation_links row after successful conversion, with NEW.organization_id.
- Runs in the tenant-aware model and has organization_id-bearing rows/relationships.

Risk:
- Production may convert a reservation into a sale for a different buyer.
- Previously applied deposits can be applied again because the Production body does not subtract prior applications/reversals.
- The explicit sale/reservation link expected by the commercial tenant model will be absent.
- Legacy current_user_role() is global and is not an organization-scoped authorization boundary.

Required before Production cutover:
1. Port the missing business rules deliberately, retaining the exact Production column names, journal behavior, idempotency/request identifiers, error handling, and trigger timing.
2. Add tenant ownership checks for the sale, unit, reservation, deposits, accounts, receipts, and all related parent records; do not rely only on the caller's role.
3. Preserve the two current owner/operator identities while migrating role checks to organization membership.
4. Verify unique/link constraints and composite tenant FKs for sale-reservation, receipt-installment, deposit-application, and journal relationships.
5. Test INSERT and UPDATE status transitions, buyer mismatch, partial refund, full refund, prior application, reversal, repeat trigger invocation, concurrent sale attempts, and sale-price ceiling on a restored Production clone.
6. Assert journal balance, exactly-once application, receipt totals, reservation status, and link row after each scenario.

### 2) allocate_unit_receipt_to_installments — identical body, tenant boundary still needs proof

The Production and Development function bodies inspected in this review are identical:
- Only completed receipts are allocated.
- Remaining receipt amount is allocated against due installments in due_date/installment_no order.
- Installment rows are locked FOR UPDATE.
- Allocations are inserted against installment_id and receipt_id.

The function itself does not explicitly compare organization_id. It is SECURITY DEFINER, so RLS is not a substitute for tenant validation inside the privileged execution path.

Required before cutover:
- Prove that the receipt -> sale -> installment ownership chain is enforced by the Phase 03 composite foreign keys and all relevant tenant assignment triggers.
- Confirm the trigger fires only after tenant assignment has populated organization_id on the parent receipt.
- Add explicit organization checks to the Production-specific function if the restored-clone tests cannot prove the full chain.
- Test cross-organization receipt/sale/installment combinations, overpayment, partial allocation, concurrent receipts, and repeat status updates.
- Confirm no allocation can be inserted against an installment belonging to another organization, even when the caller can create a completed receipt in their own organization.

### 3) protect_user_profile_role — legacy identity bridge

Production and Development function bodies inspected are identical. The trigger calls public.current_user_role() and protects changes to user_profiles.role using the legacy global owner/operator model.

This is not suitable as the long-term SaaS organization authorization mechanism. The user_profiles table is a legacy identity bridge and must be preserved for the existing two Auth users during cutover.

Required before cutover:
- Define whether user_profiles.role remains a compatibility field after organization_members becomes authoritative.
- Ensure an organization owner cannot gain or change a platform_admin role through this legacy trigger.
- Ensure organization-scoped role changes are authorized against the same organization and cannot mutate another organization's membership.
- Preserve existing Auth users and user_profiles rows.
- Add tests for owner, operator, cross-organization member, unauthenticated caller, and platform-admin separation.
- Do not remove this trigger or rewrite profile roles until the compatibility plan is tested.

## Cutover consequence

These trigger routines are part of the Production-specific RPC/trigger port. Do not apply Development function definitions directly to Production: the schemas and behavior have drifted. The required sequence remains:
1. Backup and successful restore rehearsal.
2. Apply the reviewed reset only on the restored clone, preserving auth.users and user_profiles.
3. Apply control plane and tenant columns/constraints.
4. Apply tenant assignment triggers and tenant-aware RPC/trigger bodies.
5. Run cross-tenant negative tests and ledger integrity checks.
6. Obtain explicit release approval before any Production cutover.

## Verification record

- Production trigger definitions were read from project vfjplrmaduoxhgpcwtsr.
- Development function definitions were read from project buvaukrdvsxvfynwyoku.
- No Production DDL or DML was executed.
- No Production data was changed by this review.
