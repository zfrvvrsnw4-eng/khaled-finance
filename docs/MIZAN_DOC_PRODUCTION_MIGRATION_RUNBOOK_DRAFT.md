# Mizan Doc — Production Migration Runbook (Draft, Not Executed)
Date: 2026-12-01
Target: Production Supabase project vfjplrmaduoxhgpcwtsr
Reference: Development Supabase project buvaukrdvsxvfynwyoku
Status: Planning only. No Production changes authorized or executed.

## Hard safety constraints
- Never run `supabase db push` or replay the entire Development migration history into Production.
- Never merge a Supabase development branch into Production as a substitute for a reviewed migration.
- Never disable RLS or broadly revoke authenticated RPC execution as a shortcut.
- Preserve all existing Production users, user_profiles, owner/operator identities, accounts, journal history, transactions, investor agreements, real-estate units, reservations, contracts, receipts, refunds, installments, and settlements.
- Do not grant platform_admin.
- No live Paymob, domain attachment, or Production release promotion until separate approval.

## Verified migration-history divergence
- Production migration history currently contains 57 entries and ends at `20261123125500_create_unit_customer_statement_views`.
- Development migration history currently extends through `20261201162511_restore_private_helpers_used_by_rls_policies` and includes the tenant-control-plane baseline, tenant-scoped financial schema, owner-capital ledger, automated project closure, subscription/billing controls, Paymob duplicate-charge safeguards, and idempotency hardening.
- Production has its own real-estate schema history (`2026112300...`) that is not represented as an identical migration sequence in Development; Development instead introduced a captured legacy baseline and then tenant-scoped changes. Migration version numbers alone therefore cannot prove equivalent schema state.
- Production has 33 observed public relations (28 base tables and 5 views); Development has 56 (50 base tables and 6 views). Production has no `organization_id` column in any of its observed public relations; Development has 45 tenant-scoped public base tables. The remaining global tables/views need explicit classification.
- Production currently has 58 public RLS policies; 57 rely on the legacy global `current_user_role()` helper. Production trigger inventory includes the three high-risk functions listed in Stage 4, including two SECURITY DEFINER triggers for receipt allocation and reservation conversion.
- Production currently has 14 public SECURITY DEFINER routines executable by `authenticated`; all have a pinned `search_path=pg_catalog, public, pg_temp`, 13 of the 14 business routines call the legacy global role helper, and none of the 14 references `organization_id`. The fourteenth routine is the legacy `current_user_role()` resolver itself. This is not tenant isolation: each routine needs a tenant-aware authorization rewrite or an explicitly documented safe replacement before SaaS release.

## Stage 0 — Freeze and capture
1. Record current Production schema/migration version, table counts, function signatures, trigger definitions, grants, policies, views, indexes, and constraints.
2. Obtain a provider-supported Production backup/PITR restore point and verify restore instructions.
3. Create an isolated rehearsal database from a genuine Production backup. A Supabase development branch alone is not acceptable because it does not include Production data.
4. Record row counts and accounting control totals before any rehearsal migration: cash/bank balances, investor capital, project funds, posted journal debits/credits, open settlements, active reservations, contract totals, receipts, refunds, and installment balances.


## Read-only Production baseline snapshot (2026-12-01)
These are exact row counts captured from Production for migration rehearsal planning. No Production data was changed.

| Table | Rows |
|---|---:|
| accounts | 7 |
| people | 2 |
| projects | 4 |
| agreements | 2 |
| transactions | 9 |
| journal_entries | 13 |
| journal_lines | 26 |
| project_settlements | 1 |
| settlement_allocations | 2 |
| settlement_payments | 0 |
| project_units | 0 |
| unit_reservations | 0 |
| unit_sales | 0 |
| unit_sale_receipts | 0 |
| unit_installments | 0 |
| unit_installment_allocations | 0 |
| unit_reservation_deposits | 0 |
| unit_reservation_deposit_applications | 0 |
| unit_reservation_deposit_refunds | 0 |

Accounting controls:
- 12 posted journal entries / 24 posted journal lines: total debits EGP 50,131.00; total credits EGP 50,131.00; difference EGP 0.00.
- One draft journal entry / two draft lines is not posted; its current draft debit-credit difference is EGP 1,000.00. Do not silently post, delete, or rewrite it during tenant migration; preserve draft state and separately review it.
- There are no unit sales, reservations, receipts, installments, or deposit rows in this snapshot, but Production's real-estate schema must still be preserved and reconciled.
- Production does not currently contain `unit_sale_refunds`; Development has this capability. Also compare the additional owner-capital, sale-cancellation, reservation-application reversal, and reservation-to-sale link structures before planning any additions.
- The row counts are a point-in-time baseline only; re-capture them immediately before any approved migration and compare them after migration.

- Production currently has exactly two `user_profiles` roles: one `owner` and one `operator`. The rehearsal mapping should create one initial organization and corresponding `organization_members` rows (`organization_owner` and `operator`) while preserving the existing auth users and profiles. Verify both auth user IDs and email ownership from the backup before any insert; do not infer identity from display names.
- Production's `projects` schema uses legacy `baba_loss_share_pct`, while Development uses the renamed `legacy_developer_loss_share_pct` plus project-type and owner-capital-basis fields. Treat this as a reviewed data-preserving rename/backfill, not an additive blind copy.
- Production has no owner-capital movement/closure ledger or owner-capital settlement snapshots. For each of the four existing projects, derive any opening owner-capital basis only from reconciled source records and explicit owner confirmation; do not infer a nonzero opening balance.
- The real-estate workflow tables in Production are currently empty, and some lifecycle tables present in Development are missing in Production. Create/port the required sale-refund, sale-cancellation, reservation-application-reversal, and reservation-to-sale link structures only after schema/FK review, with no synthetic historical rows.


## Exact table inventory reconciliation
Read-only catalog comparison on 2026-12-01: Development has 50 public tables/views reported by the table inventory; Production has 28. There are no Production-only names. Development-only inventory is:

**Core SaaS tenancy and subscription (9):** `organizations`, `organization_members`, `platform_admins`, `subscription_plans`, `subscriptions`, `billing_events`, `organization_settings`, `platform_audit_logs`, `organization_invitations`.

**Real-estate / owner-capital lifecycle (7):** `project_owner_capital_movements`, `settlement_owner_capital_snapshots`, `project_owner_capital_closure_payments`, `unit_sale_refunds`, `unit_sale_cancellations`, `unit_reservation_deposit_application_reversals`, `unit_sale_reservation_links`.

**Commercial inventory tables (4):** `commercial_product_categories`, `commercial_products`, `commercial_warehouses`, `commercial_stock_movements`. These are outside the approved Mizan Doc scope and MUST NOT be ported to Production.

**Payment provider operations (2):** `subscription_payment_orders`, `paymob_duplicate_charge_alerts`. Keep disabled and out of the launch migration until a genuine Paymob sandbox-to-webhook reconciliation is completed and explicitly approved.

Thus 16 Development-only tables are within SaaS, owner-capital, and real-estate lifecycle scope, but their creation must be staged after tenant foundations and authorization. Two payment-provider tables remain deferred; four commercial inventory tables remain excluded.

Important column-level differences on shared tables:
- `projects`: Production has `baba_loss_share_pct`; Development has `legacy_developer_loss_share_pct` and additional project type / owner-capital basis fields. Preserve the existing numeric values through a reviewed rename or compatibility migration; do not reset them.
- `settlement_allocations`: Production uses `baba_profit_cut`; Development uses `developer_profit_share` and adds `organization_id`. Preserve historical settlement snapshots and values; reconcile this naming change before function/view migration.
- `accounts`, `people`, `agreements`, `transactions`, `journal_entries`, `journal_lines`, `project_settlements`, `settlement_allocations`, `settlement_payments`, and the real-estate tables all need organization_id backfill before their new NOT NULL/FK/RLS contract can be enabled.
- Existing `unit_sales` and other real-estate tables are empty in the captured Production baseline, but their columns and trigger behavior still need to be reconciled; do not assume emptiness makes schema replacement safe.

## Stage 1 — Schema reconciliation
Latest live catalog comparison: Production has 28 public base tables (plus public views), all 28 with RLS enabled, and none of its 33 observed public relations exposes an `organization_id` column. Development has 50 public base tables (plus public views), all 50 with RLS enabled; 45 base tables are tenant-scoped and five are global: organizations, platform_admins, platform_audit_logs, subscription_plans, user_profiles. Development also has tenant-scoped support tables and new finance/owner-capital structures that do not exist in Production. These are materially different schemas, not a simple missing-migration tail.
1. Compare all 28 Production tables to Development table-by-table and column-by-column.
2. Identify missing Development tables and columns, but add only the structures required by approved product scope.
3. Add organizations and organization_members in the rehearsal copy.
4. Create the initial organization mapping for existing Production data without changing any existing user identity.
5. Add organization_id to each tenant-owned financial/real-estate table. Backfill all historical records to the correct organization before setting NOT NULL.
6. Add composite tenant-consistent foreign keys and indexes only after verifying every historical relationship.
7. Keep platform/global tables global; do not blindly add organization_id to all tables.

## Stage 2 — Role and row authorization
1. Port the organization-aware membership model and role resolver, not the legacy global role logic.
2. Require active membership in the selected organization; reject missing, suspended, ambiguous, or unauthorized organization context.
3. Production currently has 58 public RLS policies across all 28 tables; 57 of those policies reference the legacy global `current_user_role()` helper. None is a literal unconditional TRUE policy. This confirms that simply adding tenant columns will not create tenant isolation: policy predicates must be deliberately replaced with organization membership checks.
4. Port RLS policies using organization membership and correct role sets for owner, accountant, operator, and viewer.
5. Confirm every exposed table has RLS and correct grants.
6. Verify views use security_invoker where appropriate.
7. Keep privileged implementation functions in a non-exposed schema with strict search_path and explicit auth/organization checks.
8. Additional Development finding: the product owner confirmed `private` is NOT listed in Data API Exposed schemas. Catalog privileges show `authenticated` has USAGE on `private` and EXECUTE on 47 of its 59 SECURITY DEFINER functions after least-privilege corrections; `anon` has no USAGE and no executable routines. This is an internal database privilege surface, not a PostgREST RPC surface while `private` remains unexposed. Public SECURITY INVOKER wrappers call private implementations and require the caller's EXECUTE privilege, so blanket revocation would break app RPCs. Preserve only the necessary internal grants after dependency mapping; do not blindly revoke USAGE/EXECUTE. Supabase documents custom schema API exposure here: https://supabase.com/docs/guides/api/using-custom-schemas.

## Stage 3 — Financial RPC migration
Development contains private-schema tenant-aware implementations for these 13 business RPCs, with tenant guards in their bodies:
- approve_project_settlement(uuid)
- cancel_transaction(uuid,text)
- close_project_after_reconciliation(uuid,uuid,date,text)
- create_account_with_opening_balance(text,text,uuid,uuid,text,numeric,text)
- edit_transaction(uuid,text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,text,uuid)
- prepare_project_settlement_v2(uuid)
- record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid)
- record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,uuid)
- record_investor_settlement_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)
- record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)
- record_unit_reservation_deposit(uuid,uuid,numeric,timestamptz,text,uuid)
- record_unit_reservation_deposit_refund(uuid,uuid,numeric,timestamptz,text,uuid)
- reverse_investor_settlement_payment(uuid,text)
- reverse_project_owner_closure_payment(uuid,text)

Note: record_and_post_transaction has two overloads in Development; Production currently exposes the 9-argument signature. Keep the app-facing signature stable and retire unsafe legacy overloads only after confirming no client references remain.
- current_user_role() must become an invoker-safe public wrapper over the private organization-aware resolver, not a public SECURITY DEFINER implementation.
- Compare every referenced column, enum/check constraint, FK, and side effect against Production before porting. Development functions are reference implementations, not drop-in migrations.

## Stage 4 — Trigger hardening
Review and test:
- allocate_unit_receipt_to_installments()
- convert_active_reservations_on_unit_sale()
- protect_user_profile_role()
The first two rely on tenant assignment/parent consistency around their trigger writes rather than an explicit current-organization guard in their function body. Prove the whole trigger chain rejects cross-tenant references before porting.
The user_profiles role trigger uses the legacy global role helper; reconcile it with organization_members and the self-read-only policy. Do not simply drop it or copy it unchanged.

## Stage 5 — Negative and accounting tests on the restored copy
Use two separate organizations with distinct owner, accountant, operator, and viewer identities.
- Attempt SELECT/INSERT/UPDATE/DELETE using foreign organization UUIDs.
- Substitute foreign project, person, account, agreement, transaction, journal, settlement, unit, reservation, sale, receipt, refund, and installment IDs into every relevant RPC.
- Verify all unauthorized attempts fail without partial writes.
- Verify owner/accountant/operator allowed workflows and viewer read-only restrictions.
- Verify posted journals remain balanced; idempotency/replay protections; edit/cancel/reversal audit trails; investor and owner payout calculations; real-estate deposit conversion, refunds, receipts, and installment allocation.
- Compare pre/post accounting control totals and row counts.

## Stage 6 — Auth and operational readiness
- Enable leaked-password protection in the rehearsal project (requires Supabase Pro or higher; current Free plan cannot enable it) and test signup, login, password reset, and invite acceptance. Do not upgrade without owner approval; retain the current compromised-password warning UX as a partial mitigation only.
- Verify backup/restore and recovery procedure.
- Run Supabase security, performance, and health checks.
- Confirm production monitoring, audit access, and incident rollback plan.

## Stage 7 — Release gate
Only after every rehearsal stage passes:
1. Present exact migration plan, expected lock time, rollback method, and backup identifier.
2. Obtain explicit owner approval for Production DDL/data migration.
3. Apply reviewed migrations in small ordered batches during a maintenance window.
4. Verify all control totals, roles, RLS, RPCs, and real-estate workflows in Production.
5. Keep Paymob disabled until successful real end-to-end merchant test; connect mizandoc.site only after Production security sign-off.

## Current status
- User-confirmed manual owner/accountant/operator tests: passed; user also confirmed desktop/mobile UI review has no reported issues.
- Development RLS coverage: all 50 public base tables; 45 tenant-scoped and five global.
- Development Data API boundary: user confirmed `private` is not in Exposed schemas. Authenticated has USAGE and EXECUTE on 47 of 59 private SECURITY DEFINER functions after migrations `20261201162144_revoke_unneeded_private_helper_execute` and `20261201162511_restore_private_helpers_used_by_rls_policies`. Eight helpers were restored because public RLS policies call them directly; three helpers with no public RPC, policy, or view dependency remain revoked. Public SECURITY INVOKER wrappers retain their entrypoint grants. `anon` has no USAGE or executable private SECURITY DEFINER routines. No blanket revoke performed.
- Production RLS coverage: all 28 public base tables; none is tenant-scoped yet.
- Production RLS policy review: 57/58 policies still rely on the legacy global role helper.
- Latest Development migration history ends at `20261201162511`; Production ends at `20261123125500`. Exact `pg_class` inventory: Development 50 base tables + 6 views; Production 28 base tables + 5 views.
- Performance and health issue scans: no warnings in either environment.
- Security: Development warning is leaked-password protection disabled. Production additionally has 14 authenticated-callable SECURITY DEFINER functions and the same leaked-password warning.
- Production remains unchanged. This runbook is not an executable migration.


## Superseding migration-history correction — 2026-12-01

A fresh exact comparison of all branch migration filenames against the live Development migration ledger supersedes any earlier note that described only 15 pending migrations or compared only timestamps.

- Branch: 188 SQL migration files.
- Development ledger: 140 applied versions.
- Exact version matches: 93.
- Branch files not recorded as applied: 95.
- Applied Development versions missing from the branch: 47.
- Duplicate 14-digit version prefixes in branch: 0.

This is substantial history divergence, not a simple pending tail. **No migration application, migration repair, or bulk replay is safe until every one of the 95 branch-only and 47 applied-only versions is reconciled by exact version and intent.** See `docs/commercial/DEVELOPMENT_MIGRATION_HISTORY_AUDIT_2026-12-01.md` for the full version lists and recovery sequence.

No Supabase database writes or manual tests were performed during this audit. Production remains untouched.
