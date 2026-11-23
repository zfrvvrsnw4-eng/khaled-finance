# Tenant migration rehearsal — production schema inventory

**Status:** schema-only legacy baseline reconstructed in the isolated development project; tenant columns and composite foreign keys added there only. No production schema or production row data has been changed or copied. Financial RLS remains default-deny in development until tenant-aware RPCs and policies are complete.

## Production inventory captured 2026-11-23

The production database currently has 28 public base tables. RLS is enabled on all 28, but the existing authorization model is global owner/operator rather than organization isolation.

### Table groups

| Domain | Tables |
|---|---|
| Identity and core records | `user_profiles`, `people`, `projects`, `agreements` |
| General ledger | `accounts`, `transactions`, `journal_entries`, `journal_lines`, `audit_logs`, `transaction_audit_log` |
| Settlement and investor obligations | `project_settlements`, `settlement_allocations`, `settlement_agreement_snapshots`, `settlement_payments`, `party_loss_ledger`, `party_loss_recovery_links`, `project_closures`, `project_closure_payments` |
| Real estate and project costs | `project_units`, `unit_sales`, `unit_installments`, `unit_installment_allocations`, `unit_sale_receipts`, `unit_reservations`, `unit_reservation_deposits`, `unit_reservation_deposit_refunds`, `unit_reservation_deposit_applications`, `project_cost_entries` |

The production schema contains foreign-key relationships across these groups. Schema-only references are maintained in `production-schema.types.ts` and the SQL baseline files under `supabase/baseline/`. Important chains include:
- `projects → agreements / accounts / transactions / project_settlements / project_units / project_closures / project_cost_entries`
- `transactions → journal_entries`; `journal_entries → journal_lines`
- `project_settlements → settlement_allocations → settlement_payments`
- `project_settlements → party_loss_ledger → party_loss_recovery_links`
- `project_units → unit_reservations / unit_sales → unit_installments / unit_sale_receipts`
- `unit_reservations → unit_reservation_deposits → refunds / applications`

## Tenant ownership rules

1. `user_profiles` is an identity/profile table, not a tenant-owned financial record. Platform roles live in `platform_admins`; customer roles live in `organization_members`.
2. Every customer business table must have a non-null `organization_id` before customer-facing access is enabled.
3. `people`, `projects`, and `accounts` are organization roots. Accounts remain organization-owned even when `project_id IS NULL` (shared treasury/bank accounts).
4. Direct children inherit organization ownership from their parent. A child must never be assigned an organization independently of its referenced parent.
5. A project-scoped record must match both the organization and project. A person/account/transaction/settlement/journal reference must also be in the same organization.
6. Preserve existing UUID primary keys. Add `UNIQUE (organization_id, id)` to tenant tables and composite foreign keys such as `(organization_id, project_id) REFERENCES projects(organization_id, id)` wherever the relationship is tenant-scoped.
7. Optional foreign keys remain nullable, but when populated must match the same organization.
8. Shared accounts with no project are not global across customers; they are shared only inside their owning organization.

## Backfill dependency order

The rehearsal should assign a single legacy organization to every existing production record, then validate each relationship in dependency order:

1. `people`, `projects`, `accounts` (including project-null shared accounts).
2. `agreements`, `transactions`, `project_settlements`, `project_units`, `project_closures`, `project_cost_entries`.
3. `journal_entries`, `settlement_allocations`, `settlement_agreement_snapshots`, `party_loss_ledger`, `unit_reservations`, `unit_sales`.
4. `journal_lines`, `settlement_payments`, `party_loss_recovery_links`, `project_closure_payments`, `unit_reservation_deposits`, `unit_installments`, `unit_sale_receipts`.
5. `unit_installment_allocations`, `unit_reservation_deposit_refunds`, `unit_reservation_deposit_applications`.
6. `audit_logs` and `transaction_audit_log` after inspecting their actor/target references and retention requirements.

The exact parent derivation for each table must be finalized from its full column and constraint definition before writing the backfill. Where a row has multiple parent references (for example, a payment has an allocation, account, transaction, and journal entry), all parent organization IDs must agree. Any disagreement is a hard-stop reconciliation issue, not a reason to choose one parent arbitrarily.


## Financial RPC and trigger migration requirements

The read-only production inventory includes financial SECURITY DEFINER entry points that must be audited before any tenant rollout. High-impact operations include:
- Transaction creation/edit/cancel/reversal: `record_and_post_transaction`, `edit_transaction`, `cancel_transaction`, `reverse_transaction_journal`.
- Journal posting: `post_journal_entry`.
- Settlement preparation/approval: `prepare_project_settlement_v2`, `approve_project_settlement`.
- Investor/owner payments and reversals: `record_investor_settlement_payment`, `reverse_investor_settlement_payment`, `record_project_owner_closure_payment`, `reverse_project_owner_closure_payment`.
- Project closure: `close_project_after_reconciliation`.
- Real-estate deposits/receipts/refunds: `record_unit_reservation_deposit`, `record_unit_reservation_deposit_refund`, `record_unit_sale_receipt`, and receipt/installment allocation functions.

For every RPC and trigger function:
1. Verify the caller identity from `auth.uid()`; never accept a client-supplied user or organization as proof of access.
2. Resolve the organization from a database-owned parent row or validate it against `organization_members` before reading or writing.
3. Validate that every referenced project, person, account, transaction, settlement, journal entry, sale, unit, and payment belongs to that same organization.
4. Keep privileged functions narrowly scoped, use a fixed `search_path`, revoke default `PUBLIC` execution, and grant only the intended roles.
5. Prefer `SECURITY INVOKER`; where `SECURITY DEFINER` is required for atomic accounting or RLS helper access, document the reason and test direct RPC abuse and cross-tenant IDs.
6. Preserve idempotency keys, row locks, double-entry balancing, reversal records, audit logs, and existing settlement/closure invariants.

The control-plane RLS test does not certify these legacy financial RPCs. Production has 46 public functions, including 21 SECURITY DEFINER functions and two overloads of `record_and_post_transaction`; all require tenant authorization review before customer data-plane access is enabled. Their schema-only definitions are preserved in `supabase/baseline/010_functions_*.sql`.

## Current isolated development status (2026-11-23)

The development project now contains the full legacy schema snapshot and the first tenant-isolation layer. This is separate from production; production still has zero `organization_id` columns.

- 28 legacy financial tables; 5 security-invoker views; 46 copied legacy functions; 20 copied triggers.
- 27 business tables now have `organization_id NOT NULL`; `user_profiles` remains a global identity/profile table and is intentionally inaccessible to customer browser roles.
- 86 tenant-related foreign keys: 27 organization foreign keys plus 59 same-organization composite foreign keys.
- 27 unique indexes on `(organization_id,id)`.
- 27 tenant read policies; authenticated users have SELECT only. Direct INSERT/UPDATE/DELETE is not granted.
- Legacy financial RPC functions are not callable by authenticated browser users until individually adapted and tested for tenant authorization.
- RLS tests passed for owners, accountants, operators, viewers, a second tenant, and an unrelated user; cross-tenant project/account foreign keys were rejected.
- No production rows or production schema changes were made. The development legacy tables are empty.

This is a deliberately read-only stage. It is not yet safe to enable financial writes or expose the old application.

## Required rehearsal checks

- Row counts before and after for all 28 tables.
- No null organization IDs in tenant tables after backfill.
- No cross-organization foreign-key references.
- No orphaned parent references.
- Reconcile journal entry debits and credits, posted transaction links, cash/bank balances, project capital, investor balances, settlement allocation totals, settlement payouts/reversals, loss recovery links, project closure payables, and real-estate receipts/installments/refunds.
- Verify the user's accounting rules remain intact: open-ended agreements do not expire automatically; the parent's percentage applies only to the investor's personal profit; parent payable accrues but is not paid during periodic settlements; payment occurs only after project closure and cash collection.
- Exercise SELECT/INSERT/UPDATE/DELETE and every financial RPC as platform admin, organization owner, accountant, operator, viewer, and an unrelated tenant user.
- Attempt cross-tenant IDs in every composite reference and confirm the database rejects them.
- Test idempotency and reversal behavior under concurrent requests.

## Release gate

The baseline has been reconstructed in development: 28 financial tables, 66 original foreign keys, 59 non-constraint indexes, 46 public functions, 20 triggers, and five security-invoker views. Twenty-seven tenant-owned tables now have nullable `organization_id` columns and 59 composite foreign keys. Rollback-only tests confirmed that agreements, accounts, and journal entries cannot reference records from another organization. An organization-context helper reads the `x-organization-id` request header, verifies active membership, and refuses ambiguous multi-organization sessions without an explicit selection. A financial-record trigger derives child organization IDs from their parent records and rejects mismatched or unauthorized organization IDs. This still is not a release-ready tenant migration: the active-organization selector is not yet wired into the complete financial UI; tenant RLS policies and authenticated grants remain default-deny; SECURITY DEFINER financial RPCs still need tenant-aware authorization or safe invoker conversion; full role tests, backfill, and financial reconciliation remain open. Do not apply any of these changes to production.
