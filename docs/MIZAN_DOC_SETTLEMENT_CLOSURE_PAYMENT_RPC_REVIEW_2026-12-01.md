# Mizan Doc — Settlement and Closure Payment RPC Review (2026-12-01)

Status: Read-only Production/Development review. No SQL changes executed.

## Functions reviewed
- record_investor_settlement_payment
- reverse_investor_settlement_payment
- record_project_owner_closure_payment
- reverse_project_owner_closure_payment

## Development tenant protections observed
- Investor payout creation checks the organization of the settlement allocation and payout account before reading either record.
- Investor payout reversal checks the organization of the settlement_payments row; the linked transaction is then reversed through the transaction reversal function, which independently checks transaction organization.
- Project closure payout creation checks project_closures and payout account organization.
- Project closure payout reversal checks project_closure_payments organization and uses the guarded transaction reversal path.
- The shared organization-assignment trigger maps settlement/payment rows to their parent allocation/closure, account, transaction, and journal records and rejects mismatched parent organizations.
- Public frontend functions are SECURITY INVOKER wrappers around private SECURITY DEFINER implementations.

## Findings requiring correction or proof

### 1. Request ID lookups are global
Both payout creation implementations look up request_id globally (settlement_payments.request_id and project_closure_payments.request_id) after taking a lock based only on request_id. The current behavior prevents duplicate payments, but it is not tenant-scoped. A request UUID already used by another organization can change the caller's response path.
Required: use organization-scoped request lookup and a unique key on (organization_id, request_id), with migration and duplicate preflight. Include organization_id in advisory lock key material. Do not change Production until existing data and constraints are reviewed.

### 2. Idempotency payload comparison is incomplete
Investor payout replay compares allocation_id, account_id, amount, and payment_type, but not payment_date, reference_number, or notes. Closure payout replay compares closure_id, account_id, and amount, but not payment_date, reference_number, or notes. This does not create a second payment, but it can silently accept a changed request payload and return the earlier payment.
Required: decide and document which fields are immutable request semantics; compare all such fields on replay, normalizing optional text/date values consistently.

### 3. Role checks still use legacy global role helper
The Development implementations use public.current_user_role() = owner. I inspected the resolver: the public wrapper delegates to private.current_user_role(), which resolves the active organization and maps organization_owner -> owner, accountant -> accountant, and operator -> operator. This is tenant-aware in Development, unlike the legacy Production global resolver. Still test authorization with explicit organization switching and confirm the actual membership role assignments.

### 4. Closure profit field naming changed
Production closure payout uses project_closures.owner_profit_due. Development private implementation uses developer_profit_due. This appears consistent with the new commercial vocabulary but must be confirmed against the approved financial meaning and migration mapping; preserve historical numeric values and do not silently recalculate.

### 5. Accounting and workflow behavior to preserve
- Investor payouts must only pay approved settlement allocations and must not exceed net payable less completed payments.
- Payout must validate active EGP cash/bank account, correct project association, debit normal balance, sufficient cash balance, and sufficient investor-profit payable liability.
- Owner/developer closure payout must only pay the approved closure due, use the project-specific payable liability account, and validate sufficient cash and payable balances.
- Payment reversal must reverse the linked transaction journal, mark the payment reversed, store actor/time/reason, and prevent generic transaction edit/cancel from bypassing the dedicated workflow.
- Each payment, transaction, journal header, journal lines, audit record, and reversal must remain in the same organization.

## Acceptance tests
- Cross-organization allocation/closure/payment/account/transaction IDs are rejected.
- Cross-organization payout request_id cannot reveal or return another organization's payment.
- Same request ID and identical payload returns the same payment; same ID with different financial or metadata payload is rejected according to the approved contract.
- Concurrent payout requests cannot overpay an allocation or closure due, and cannot overspend cash or payable liability.
- Reversal of a payout is exactly-once under concurrent calls.
- Generic transaction edit/cancel continues to reject payout transactions.
- Journal entry and lines are balanced, tenant-scoped, and tied to correct payment and transaction records.
- Historical closure profit field values survive the owner_profit_due -> developer_profit_due mapping exactly.
- Owner/operator/accountant authorization matches the approved per-organization role matrix.

## Release disposition
Development shows meaningful tenant guards and relationship-trigger coverage, but request-id scoping, replay payload semantics, and role resolution need final correction/review. Production remains unchanged. Run these tests only on an isolated restored clone before production cutover.