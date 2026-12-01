# Mizan Doc — Organization-Scoped Idempotency Release Record (2026-12-01)

## Change
The Development database migration scope_idempotency_keys_by_organization was applied successfully. Supabase recorded migration version 20261201125332.

Project: Development only (buvaukrdvsxvfynwyoku). Production was not modified.
Git branch: commercial-v2.
Migration source: supabase/migrations/20261201150000_scope_idempotency_keys_by_organization.sql.

## What changed
- Replaced global request_id uniqueness with organization-scoped unique indexes for transactions, settlement_payments, and project_closure_payments.
- Updated the private 9-argument record_and_post_transaction implementation to scope idempotency lookup and advisory lock to the active organization.
- Updated private.edit_transaction, private.record_investor_settlement_payment, and private.record_project_owner_closure_payment the same way.
- Existing rows were not rewritten. The previous global unique indexes/constraint guaranteed no duplicate request IDs during the index transition.

## Post-migration verification
- Migration history reports scope_idempotency_keys_by_organization at version 20261201125332.
- All three organization-scoped unique indexes exist with the expected (organization_id, request_id) key and non-null predicate.
- Four private function definitions contain organization-scoped request lookups and organization-qualified advisory locks.
- No duplicate (organization_id, request_id) groups were found in the post-migration check. The prior global unique indexes/constraint also guaranteed no duplicate request IDs at migration time.
- GitHub migration-safety workflow passed for the migration commit.
- Frontend/build workflow was still running at the time this record was written; do not report final build status until rechecked.

## Not yet verified
- No live authenticated end-to-end replay test has been run after this migration.
- No two-organization test has yet demonstrated that the same request UUID can be used independently in both organizations.
- No concurrency test has yet been run for transaction posting, edits, investor payouts, or closure payouts.
- Metadata replay comparison remains incomplete for payment_date, reference_number, and notes in payout functions.

## Production disposition
No Production migration or function update was executed. Port only after full clone rehearsal, authenticated integration tests, backup/restore rehearsal, and explicit cutover approval.

## Follow-up hardening (Development only)

The following follow-up migrations were also applied successfully to Development:

| Migration | Supabase recorded version | Functions |
|---|---:|---|
| strict_payment_replay_payloads | 20261201125718 | investor settlement payout; project owner closure payout |
| scope_unit_reservation_idempotency | 20261201130053 | reservation deposit; reservation deposit refund |
| scope_cost_and_unit_sale_idempotency | 20261201130220 | project cost; unit sale receipt; unit sale refund |
| harden_owner_capital_closure_payment_replay | 20261201130315 | owner-capital closure profit payment |

### Follow-up verification
- Investor and owner closure payout replay now checks normalized reference number and notes, and compares the payment date only when the caller explicitly supplied one.
- Reservation deposit and refund lookups, transaction request checks, and advisory lock keys now include the active organization. Their replay checks also compare explicit dates and normalized notes.
- Project-cost and unit-sale receipt/refund idempotency lookups and lock keys are organization-scoped. Replay checks compare relevant date and description/reference/notes fields.
- Owner-capital closure payout lock is organization-scoped. Its replay check no longer compares a newly generated `now()` timestamp when the retry omitted the date; it also checks reference number and notes.
- The four new migration versions are present in Development migration history.
- Function-definition verification confirmed the expected scope and replay checks in the updated functions.

### Remaining release gates
- No authenticated end-to-end test or concurrency test has yet exercised these new paths.
- The Development sample currently contains two organizations with one active `organization_owner` membership each; no accountant/operator membership was observed. Confirm intended membership and role assignment before release. No role was changed.
- Cross-organization reuse of the same request UUID still needs a live authenticated test using separate valid records in each organization.
- Backup/restore rehearsal, restored-clone negative tests, Production RPC/trigger port, and explicit Production cutover approval remain mandatory.


## Final unique-key audit (Development)

A full `pg_indexes` scan found two additional legacy global constraints after the earlier follow-up:
- `unit_reservation_deposit_application_reversals(request_id)`
- `unit_sale_cancellations(request_id)`

Preflight confirmed `organization_id` and `request_id` are NOT NULL on all seven affected legacy tables, and no foreign keys reference the two request-id unique constraints being replaced. The following migrations were applied successfully to Development:

| Migration | Supabase recorded version | Tables |
|---|---:|---|
| scope_legacy_request_id_constraints | 20261201130539 | project_cost_entries, unit_reservation_deposit_refunds, unit_reservation_deposits, unit_sale_receipts, unit_sale_refunds |
| scope_unit_sale_cancellation_request_ids | 20261201130617 | unit_reservation_deposit_application_reversals, unit_sale_cancellations |

A final scan now shows every unique request-id index in the public schema is organization-scoped (14 indexes/keys, including transactions, payouts, inventory movements, owner-capital operations, costs, reservation deposits/refunds, unit-sale receipts/refunds/cancellations, and project owner-capital basis). A duplicate-group check across all 14 scopes returned zero duplicate (organization_id, request_id) groups.

These are schema and function-definition verifications only. Authenticated replay, cross-organization same-UUID, and concurrent transaction tests remain outstanding. Production remains untouched.


## Cancellation retry hardening

Migration `harden_unit_sale_cancellation_replay` was applied to Development (Supabase version 20261201130746). The unit-sale cancellation function now scopes its existing-cancellation lookup to the active organization and only returns the prior cancellation when both `request_id` and normalized cancellation reason match. Reusing the same sale cancellation with a different request ID or reason now raises an explicit error instead of silently returning the prior cancellation.

Post-change function-definition verification confirmed the organization-scoped lookup and both replay comparisons. This remains a definition-level check, not an authenticated end-to-end cancellation test.


## Generic cancellation protection for owner-capital closure payouts

Migration `protect_owner_capital_closure_payout_cancellation` was applied to Development. The generic `cancel_transaction` path previously protected investor settlement payments and legacy project closure payments, but did not recognize the newer `project_owner_capital_closure_payments` ledger. That omission could allow a generic transaction cancellation to reverse the journal while leaving the dedicated payout record marked completed.

The function now:
- rejects generic cancellation when the transaction belongs to a newer owner-capital closure payout, directing the caller to the dedicated reversal workflow;
- scopes the transaction row lock and status update to the active organization;
- retains the initial `require_financial_record_org('transactions', ...)` guard.

Post-migration definition checks confirmed all three controls. No live payout was modified, and no authenticated reversal test has yet been performed.


## Dedicated payout reversal tenant scoping

Migration `scope_dedicated_payout_reversals` was applied to Development. Both the investor settlement payout reversal and the legacy project-owner closure payout reversal now constrain payment and linked transaction row locks/updates to the active organization, in addition to their initial financial-record organization guard. Function-definition checks confirmed the explicit organization predicates. This does not replace the required authenticated test of a reversal attempt using a payment ID from another organization.


## Inventory movement and final-close replay hardening

Migration `harden_stock_movement_and_project_close_replay` was applied to Development (version 20261201131652).

- Commercial stock movement retries now take an organization-scoped request lock before lookup. If the request ID exists, the function compares product, warehouse, project, movement type, quantity at the stored 3-decimal precision, inbound unit cost at the stored 2-decimal precision, explicitly supplied movement date, normalized reference, and normalized notes. A changed payload raises a conflict instead of returning the previous movement. The product/warehouse stock lock is also organization-scoped.
- Final project-close advisory locks now include the organization. Project, final settlement, and prior closure row locks are explicitly constrained to the active organization. A retry against an existing closure must also match normalized notes, settlement, and closing date.
- Function-definition verification confirmed all expected changes.

No actual stock movement or project close was executed as part of this schema-only migration. Authenticated replay and concurrency tests remain release gates.


## Transaction edit and unit-sale cancellation hardening

- Migration `harden_edit_transaction_replay_and_payout_guards` applied to Development (version 20261201131917). An edit retry now returns the prior replacement only when the replacement transaction's full business payload and the audit reason match the retry. A changed payload or reason using the same request ID is rejected. Original/replacement transaction reads and updates are explicitly scoped to the active organization. The edit routine also refuses generic editing of transactions linked to the newer owner-capital closure payout ledger, preserving its dedicated reversal path.
- Migration `scope_unit_sale_cancellation_lock` applied to Development. The cancellation advisory lock now includes the active organization, avoiding unnecessary cross-tenant lock contention.
- Definition checks confirmed the edit payload/reason comparisons, dedicated payout guard, and organization-scoped updates.


## Authenticated rollback-only integration tests (Development)

Executed using the real `authenticated` database role and organization membership claims. All generated test transactions, journal entries, audit rows, and temporary accounts were rolled back and verified absent afterward.

1. **Transaction post/replay/payload mismatch:** posted a test transfer through the public RPC, repeated the exact same request ID and payload, and confirmed the retry returned the same transaction ID. Reusing that request ID with a different amount was rejected.
2. **Cross-organization request ID reuse:** in one transaction, organization A successfully posted and replayed a transfer; then organization B (using its own owner membership) created temporary bank/project-funds accounts and successfully posted a different transfer using the exact same request UUID. This proves the composite organization/request uniqueness and active-organization lookup allow independent use across tenants.
3. **Transaction edit/replay/payload mismatch:** created a temporary transfer, edited it through the public RPC, repeated the exact edit request and confirmed the same replacement ID was returned. Reusing the edit request ID with a different amount was rejected.
4. Post-rollback checks returned zero persisted test transactions, zero test accounts, and zero test audit rows.

These tests cover authenticated RPC execution, exact replay, changed-payload rejection, and cross-tenant request-ID reuse for transaction posting/editing. They do not yet cover simultaneous concurrent requests, inventory movements, payouts, settlement approval, project close, or reversal of a real existing payout.


## Additional Development access checks

- The authenticated role has SELECT but no direct INSERT/UPDATE/DELETE grants on transactions, journal entries/lines, settlement payments/allocations, loss ledger, owner-capital closure payouts, project closure payouts, project costs, reservation deposits/refunds, or unit-sale receipts/refunds. `project_settlements` is the exception with INSERT only (tenant RLS policy); it has no direct UPDATE/DELETE grant.
- All reviewed financial ledger tables have RLS enabled. The reviewed tables expose SELECT-only policies except the tenant-scoped project-settlement INSERT policy.
- The current Development membership sample contains two active memberships, both `organization_owner`, and no accountant/operator membership. No membership was changed. Before release, explicitly decide whether this role distribution is intentional and verify operator/accountant permissions with dedicated test accounts.
- Latest Development Security Advisor remains at one warning: leaked-password protection disabled. Health Advisor reports no lints.


## Authenticated settlement and closure-payment replay tests (Development)

Using the authenticated owner role and the active organization header, tested the existing approved settlement and completed payment rows without creating or changing financial records:

- Investor settlement payment: exact retry with the original allocation, cash account, amount, timestamp, null reference/notes, and request UUID returned the existing payment ID. Reusing the same request UUID with a different reference number was rejected.
- Project owner/developer closure payment: exact retry with the original closure, account, amount, timestamp, null reference, original notes, and request UUID returned the existing payment ID. Reusing the same request UUID with different notes was rejected.
- Both checks ran inside rollback-only transactions and only exercised the idempotent existing-record path.

The existing test fixture already has its investor allocation fully paid, so a new payout was deliberately not created. This test does not prove the first-time payout posting path or payout reversal path.


## Authenticated payout reversal integration tests (Development)

Executed both dedicated public reversal RPCs as the authenticated organization owner inside one rollback-only transaction:

- Reversed the existing completed investor profit payout using `reverse_investor_settlement_payment`.
- Reversed the existing completed project owner/developer closure payout using `reverse_project_owner_closure_payment`.
- For each reversal, checked that the reversal journal was posted, contained at least two lines, balanced to zero, and that the associated payout row transitioned to `reversed` with the reversal journal ID.
- After rollback, independently verified that both original payout rows remained `completed` and zero test reversal journal entries persisted.

This verifies the reversal RPC logic and journal construction without changing the existing Development fixture.


## Authenticated final project-close replay test (Development)

- Called `close_project_with_automatic_payouts` as the authenticated organization owner against the existing completed project closure, using the original project, approved final settlement, closing date, and null notes. The routine returned the existing closure ID without issuing duplicate payouts.
- Reused the same request UUID while changing the notes; the routine rejected the conflicting retry.
- Both calls ran in a rollback-only transaction; no closure or payout records were modified.


## Stock movement RPC access correction

A permissions audit found that the commercial stock movement implementation and public SECURITY INVOKER wrapper had no EXECUTE grant for `authenticated`, despite the private SECURITY DEFINER implementation already enforcing the active organization and owner/accountant/operator role allowlist.

- Added and applied Development migration `grant_authenticated_stock_movement_rpc` (20261201140000): EXECUTE granted to authenticated on both the private implementation (needed by the invoker wrapper) and the public RPC.
- Verified the authenticated owner can now invoke the public wrapper and reaches the intended product-validation guard; the call was rollback-only and created no movement.
- This is not a full stock-module acceptance test. Development currently has zero commercial products, zero warehouses, and zero stock movements. Authenticated has no direct SELECT/INSERT grants on these three tables, and no product/warehouse CRUD RPCs were found in the schema inventory. The inventory module therefore remains blocked for end-to-end use until its secure read/create/update workflows and UI wiring are completed.


## Commercial inventory access restoration and authenticated workflow test

A source-to-schema comparison of `src/CommercialInventory.tsx` found that the UI directly reads and creates/updates products, categories, and warehouses, and reads stock movements and the `commercial_stock_balances` view. Development had tenant RLS policies for these objects but had not granted the authenticated role the corresponding table/view privileges. This made the inventory UI unable to load or save data.

- Applied Development migration `restore_commercial_inventory_authenticated_access` (20261201143000): SELECT/INSERT/UPDATE on products, categories, and warehouses; SELECT on stock movements and the stock-balance view. No direct DELETE was granted. Stock movement insertion remains exclusively through the guarded RPC.
- Authenticated rollback-only workflow test created a temporary category, product, and warehouse; recorded an opening movement; repeated the same request and received the same movement ID; verified stock balance 10 units, value 250, average cost 25; and confirmed a changed quantity using the same request ID was rejected. Product update under tenant RLS also succeeded.
- Post-rollback verification found zero persisted test categories, products, warehouses, or stock movements.

This validates the existing inventory UI's tested read/create/update path and stock movement RPC in Development. It does not replace UI browser testing or concurrent stock movement testing.


## Commercial customer/supplier UI permission correction

Source review of `src/CommercialParties.tsx` found the UI creates and reads `people` records and toggles `is_active`. Development already had the tenant-scoped `people_tenant_update` RLS policy, but the authenticated role lacked the table UPDATE grant.

- Applied Development migration `grant_people_update_for_commercial_parties` (20261201150000) to grant UPDATE while retaining the existing tenant and role RLS policy.
- Authenticated rollback-only test created a temporary customer, read it inside its organization, and successfully deactivated it. The transaction was rolled back.


## Additional inventory valuation and negative-stock tests

- In a rollback-only authenticated test, created an opening stock movement of 10 units at EGP 25, then recorded a sale of 4 units while deliberately passing an incorrect unit cost. The system valued the outgoing movement at the moving average EGP 25, leaving 6 units, stock value EGP 150, and average cost EGP 25.
- Attempted to sell 7 units when only 6 remained; the RPC rejected the movement with the expected insufficient-stock guard.
- No test inventory rows persisted after rollback.


## Cross-organization inventory isolation test (Development)

- Authenticated as organization A, created a temporary product, warehouse, and opening stock movement.
- Switched the JWT subject and active-organization header to organization B within the same rollback-only transaction.
- Verified organization B could not read organization A's product, could not see its stock-balance view row, and an attempted product update affected zero rows.
- Verified an attempted insert explicitly assigning organization A's organization_id while organization B was active was rejected by RLS.
- Rolled back all temporary inventory records.


## Owner-capital closure payout replay and reversal test (Development)

- As the authenticated organization owner, replayed the existing completed owner-capital closure payout using its exact original payload and request UUID; the original payout ID was returned.
- Reusing that request UUID with different notes was rejected.
- Executed `reverse_project_owner_capital_closure_payment` inside a rollback-only transaction. The generated reversal journal was posted, balanced, and contained at least two lines; the payout transitioned to `reversed` within the transaction.
- After rollback, the original payout remained `completed` and no test reversal journal persisted.


## Unit-sale receipt replay test (Development)

- Authenticated owner replayed an existing completed unit-sale receipt with its exact sale, account, amount, timestamp, null reference/notes, and request UUID; the original receipt ID was returned.
- Reusing that request UUID with a changed reference number was rejected.
- No data was changed (rollback-only test).
- First-time unit-sale refund execution remains untested: the existing receipt's cash/bank account currently has zero available balance, and the associated project is already completed, so a legitimate funding transaction cannot be introduced through the normal posting RPC. No balances or project status were altered to force this test.


## Owner-capital movement workflow test (Development)

- Used the active second test organization and its active project.
- In one rollback-only authenticated owner transaction, created a temporary bank account with EGP 1,000 opening balance and a project-funds account, transferred EGP 1,000 into project funds, and confirmed a zero opening owner-capital basis.
- Recorded an EGP 100 owner-capital contribution, repeated the exact request and received the same movement ID, then retried the same request UUID with EGP 101 and confirmed rejection.
- Reversed the contribution with a new request ID and next-day effective date. The contribution and reversal summed to zero signed owner-capital movement; the reversal journal was posted and balanced.
- Verified rollback left zero temporary accounts, transactions, owner-capital movements, or journals.


## Accountant/operator authorization matrix test (Development)

- In a rollback-only transaction, temporarily changed the second test organization's owner membership to `accountant`. The membership resolver returned `accountant`, and the accountant successfully created a zero-opening-balance bank account through the supported RPC.
- Temporarily changed the same membership to `operator`. The membership resolver returned `operator`, and account creation was rejected as expected.
- With a temporary draft settlement in that same organization and membership set to `accountant`, `approve_project_settlement` rejected the approval with the explicit owner-only guard.
- The transaction was rolled back. Verified the original membership remains `organization_owner`, with no test settlement or account left behind.
- This is a database-level role simulation using the existing owner identity, not a complete browser test using separately authenticated staff accounts. Real invited-user login and UI testing remain outstanding.

## Reservation deposit/refund test blocker

- Attempted to create a temporary reservation in the second Development organization to test deposit/refund RPCs. The project is currently `project_type='other'`, and the real-estate entitlement trigger correctly rejected adding a unit to it.
- That organization's trial plan does not include the `real_estate` feature. The first organization has the feature but its existing project is completed and existing units are sold; no production-like real-estate fixture is available for a safe deposit/refund cycle.
- The failed attempt was rolled back. Verified zero test units, reservations, deposit accounts, and test settlement rows remain. No entitlement or project records were changed to force the test.


## Unit reservation deposit and partial refund workflow test (Development)

- Used the first Development organization, whose Professional subscription includes the real-estate feature. Within a rollback-only transaction, temporarily changed the test project's type from `other` to `real_estate` solely to create an isolated test unit and reservation; the project type was restored by rollback.
- Created a temporary bank account with EGP 1,000 opening balance and a project-linked reservation-deposit liability account.
- Recorded an EGP 100 reservation deposit; an exact replay returned the same deposit ID.
- Recorded a partial EGP 40 refund; an exact replay returned the same refund ID. Reusing the refund request UUID with EGP 41 was rejected.
- Verified the resulting in-transaction balances: bank EGP 1,060 and remaining reservation-deposit liability EGP 60. The refund journal was posted and balanced.
- After rollback, verified the project type returned to `other` and zero test units, reservations, deposits, refunds, or accounts remained.


## Unit-sale receipt and full-refund workflow test (Development)

- Created a temporary active real-estate project under the Professional test organization, a bank account with EGP 1,000 opening balance, a project revenue account, a unit, and an active sale. All fixture rows were inside one rollback-only transaction.
- Recorded an EGP 100 sale receipt and verified exact replay returned the same receipt ID. Reusing the receipt request UUID with EGP 99 was rejected.
- Recorded a full refund of the receipt and verified exact replay returned the same refund ID.
- Verified the receipt transitioned to `reversed`, the refund reversal journal was posted and balanced, and the bank and revenue balances returned to EGP 1,000 and EGP 0 respectively.
- After rollback, verified zero temporary projects, units, sales, receipts, refunds, or accounts remained.


## Unit-sale cancellation workflow test (Development)

- In a rollback-only transaction, created a temporary active real-estate project, bank/revenue accounts, unit, and sale; recorded and fully refunded a sale receipt first.
- Called `cancel_unit_sale` with a reason and request UUID. Exact replay returned the same cancellation ID; reusing the request UUID with a different reason was rejected.
- Verified the sale transitioned to `cancelled` and the unit returned to `available`.
- Post-rollback verification found zero temporary projects, sales, cancellation records, or accounts.


## Project settlement approval and investor accrual test (Development)

- Created a temporary draft settlement for the first test organization's project, with a single investor allocation payable of EGP 100.
- Called `approve_project_settlement` as the authenticated organization owner.
- Verified the settlement transitioned to `approved` and the investor-profit accrual journal was posted with balanced debit/credit lines.
- The complete test ran in a rollback-only transaction; the temporary settlement, allocation, generated accounts, and journal were not persisted.
- Separate accountant-role simulation confirmed that an accountant cannot approve a settlement; the function returned the explicit owner-only authorization error.
