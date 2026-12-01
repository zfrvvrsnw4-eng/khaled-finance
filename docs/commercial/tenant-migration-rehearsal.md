# Tenant migration rehearsal — production schema inventory

**Status:** tenant-isolated development schema and scoped customer access are implemented and regression-tested. No production schema or production row data has been changed or copied. Development contains no legacy financial rows; full backfill and balance reconciliation remain release gates.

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

The original production inventory includes financial SECURITY DEFINER entry points. High-impact operations include:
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

The control-plane RLS test does not certify these legacy financial RPCs. Production has 46 public functions, including 21 SECURITY DEFINER functions and two overloads of `record_and_post_transaction`; all were reviewed for the isolated development tenant model. Eighteen customer-facing financial implementations now live in the non-exposed `private` schema behind SECURITY INVOKER wrappers in `public`, with active-organization and referenced-record checks. Internal reversal helpers and the legacy unscoped settlement-preparation RPC are not callable by browser users. The production definitions remain preserved in `supabase/baseline/010_functions_*.sql`.

## Current isolated development status (2026-11-23)

The development project contains the complete legacy schema snapshot and the first working tenant-isolation layer. All changes below are development-only.

- 28 legacy financial tables; five security-invoker reporting views; 46 copied legacy public functions; 20 copied triggers.
- 27 tenant-owned business tables have nullable `organization_id` columns. The trigger layer requires a valid organization for new writes; legacy columns remain nullable until imported rows are backfilled.
- 86 tenant-related foreign keys: 27 organization foreign keys plus 59 same-organization composite foreign keys.
- 27 unique indexes on `(organization_id,id)`, plus organization lookup indexes.
- Active organization is read from the `x-organization-id` request header and validated against active membership. Missing/invalid context is rejected; ambiguous multi-organization users must select an organization.
- Read RLS is scoped to the selected organization. Audit logs are restricted to owner/accountant. Selected master-data writes are enabled for owner/accountant/operator; direct writes to transactions and journal tables remain blocked and are handled through guarded RPCs.
- Eighteen customer-callable privileged financial RPC implementations are in the private schema behind authenticated SECURITY INVOKER wrappers. Core transaction creation was tested for both successful balanced posting within a tenant and rejection of cross-tenant account references.
- Rollback-only tests passed for control-plane roles, invitation authorization/revocation, active organization context, parent-derived organization propagation, cross-tenant composite foreign keys, tenant read/write RLS, and financial RPC isolation.
- The latest development Supabase security advisor scan returned zero findings. GitHub Actions runner startup failures have prevented a fresh CI result for the very latest commits; the last successful build predates the latest tenant integration changes.
- The existing financial app is now mounted inside the selected organization workspace. This is an integration milestone, not a release certification.
- No production rows or production schema changes were made. The development legacy financial tables contain no imported production records.

This is a tenant-isolated development rehearsal with selected scoped writes enabled. It is not yet a customer-ready production release.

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

The isolated development baseline now includes 28 financial tables, 66 original foreign keys, 59 additional indexes, 46 public function definitions, 20 triggers, and five security-invoker views. Twenty-seven tenant-owned tables have nullable `organization_id` columns, 59 same-organization composite foreign keys, parent-derived scope triggers, and selected-organization RLS. Eighteen customer-facing SECURITY DEFINER financial RPC implementations have been moved behind private-schema boundaries and tenant-guarded wrappers. Rollback-only tests verify core role isolation, cross-tenant reference rejection, and a balanced within-tenant transfer.

Do not apply any of these changes to production yet. Release still requires: a verified production backup/restore rehearsal; an approved legacy organization and owner identity; a data-only backfill plan with row-count and balance reconciliation; non-null enforcement after backfill; exhaustive tests of every financial RPC and all role actions; a successful fresh CI build; production Auth email/leaked-password settings; invitation email delivery; billing lifecycle; and a reviewed deployment/rollback plan.


## Current status update — 2026-12-01

This section supersedes historical Development counts and earlier test totals above:
- Development currently has **119 applied migrations**, **45 public tenant-scoped base tables with non-null `organization_id`**, and the tenant composite-FK structure described in the current release-readiness report.
- Existing rollback-only Development suites now record **90/90 passing checks** across tenant isolation, organization context, financial RPC authorization, control-plane roles, invitations, subscription lifecycle/limits, and platform subscription activation.
- Production remains at **63 applied migrations**, **28 public base tables**, all 28 with RLS enabled, but **zero** public tables with `organization_id`. Its 14 authenticated-callable public SECURITY DEFINER functions still use the legacy authorization model.
- Production ledger integrity snapshot: zero unbalanced posted journals, zero posted journals without lines, and zero active transactions without a posted journal.
- The 13 Production-applied migration versions listed in `MIGRATION_HISTORY_RECONCILIATION.md` remain unrecovered from the repository.
- No Production schema/data has been modified. This remains a rehearsal plan, not approval to run migrations.
