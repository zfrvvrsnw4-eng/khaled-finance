# Mizan Doc — Production Trigger Reconciliation
Date: 2026-12-01
Branch: `commercial-v2`
Status: read-only review; no Production changes executed.

## Scope

Compared the live function definitions in the Development project (`buvaukrdvsxvfynwyoku`) and Production project (`vfjplrmaduoxhgpcwtsr`) for:

- `public.convert_active_reservations_on_unit_sale()`
- `public.allocate_unit_receipt_to_installments()`
- `public.protect_user_profile_role()`

This is a catalog/body comparison only. It does not prove end-to-end behavior under the new tenant model.

## Findings

### 1. `convert_active_reservations_on_unit_sale()`

Both environments currently expose this as a `SECURITY DEFINER` trigger function in `public`, with a fixed search path. Production's body is materially older than Development's.

Development adds all of the following protections/behavior that are absent from the current Production body:

- Verifies that the reservation customer name matches the sale buyer name before applying the reservation deposit.
- Calculates prior deposit applications net of application reversals, avoiding re-applying amounts already applied to a previous sale.
- After converting an active reservation, writes a row to `unit_sale_reservation_links` with `NEW.organization_id`, using an idempotent conflict clause.

Production currently:
- Does not perform the buyer/reservation-name match.
- Subtracts refunds but does not subtract prior applications net of reversals.
- Does not write the tenant-aware sale/reservation link.

**Cutover requirement:** Do not replace the Production function with the Development body verbatim. Prepare a Production-specific port after Phase 01–10 schema/helpers exist. It must retain the Production business behavior while adding:
- a verified active organization context and tenant checks for the sale, unit, reservation, deposits, accounts, and all linked records;
- the buyer-name match and net-prior-application calculation from Development;
- tenant-aware link creation;
- idempotency and locking behavior proven under concurrent/replayed updates.

The trigger must be tested for INSERT and UPDATE, same-customer and different-customer sales, partial refunds, previous applications and reversals, and cross-organization IDs.

### 2. `allocate_unit_receipt_to_installments()`

The function body is currently identical in the two environments. It allocates completed sale receipts to unpaid installments in due-date/installment order and locks installment rows.

The body itself has no explicit organization comparison. Its safety therefore depends on tenant-aware parent/child constraints, organization-assignment triggers, and trigger execution ordering.

**Cutover requirement:** Before enabling this trigger in Production, demonstrate on a restored clone that:
- the receipt's sale and every target installment belong to the same organization;
- a forged or mismatched sale/installment reference is rejected;
- the tenant assignment trigger and composite foreign keys execute in the intended order;
- repeated receipt updates cannot create duplicate allocations or over-allocate installments.

If those properties cannot be proven from constraints and trigger ordering, port explicit organization checks into the trigger function.

### 3. `protect_user_profile_role()`

The function body is currently identical in both environments. It is a `SECURITY DEFINER` trigger function and calls `public.current_user_role()` to decide whether a role change is permitted.

That resolver is a legacy global role lookup in Production and is not tenant-aware. The Development migration sequence changes the role resolution model, but the trigger body still calls the public wrapper.

**Cutover requirement:** Reconcile this trigger with the new organization membership model without breaking the two existing Auth-linked owner/operator identities. Determine whether role changes on legacy `user_profiles` remain necessary after Phase 01. If retained, enforce an explicit owner authorization rule in the correct organization context; do not rely on a global role value. Verify that no customer can elevate their own role or another user's role through direct table updates.

## Required clone tests before Production cutover

1. Run the reset and Phases 01–10 only against a restorable Production clone, never the live Production project.
2. Test reservation-to-sale conversion with a matching buyer and reject a different buyer.
3. Test deposit refund + application reversal + retry; verify the amount applied is exactly the remaining refundable/unapplied amount.
4. Test cross-organization sale, unit, reservation, deposit, liability account, revenue account, receipt, and installment references; all mismatches must fail atomically.
5. Test concurrent receipt completion and replay/update paths; confirm no duplicate allocation or duplicate ledger posting.
6. Test owner/operator role changes and attempted self-escalation through both UI RPCs and direct Data API updates.
7. Re-run Phase 07 postflight and Supabase Security Advisor after the port.

## Release decision

**NO-GO for Production cutover.** The live Production functions above have not been ported or proven against tenant isolation. A backup/restore rehearsal is also still outstanding. No Production DDL or DML was performed as part of this review.
