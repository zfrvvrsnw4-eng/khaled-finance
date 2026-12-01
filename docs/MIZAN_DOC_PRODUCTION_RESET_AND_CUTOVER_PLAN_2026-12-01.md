# Mizan Doc Production reset and tenant cutover plan — 2026-12-01

Status: **Preparation only. The Production database has not been changed.**

## Confirmed business decision

The user confirmed that every financial/business record currently in Production is fictitious test data and may be deleted, including the ledger, projects, parties, agreements, settlements, and transaction history. The chosen organization legal name and customer-facing display name are both **Mizan Doc**.

This approval covers disposal of the listed legacy test records. It is not blanket approval to delete authentication identities, user profiles, subscriptions, platform administrators, or unrelated data.

## Production snapshot reviewed

Project: `vfjplrmaduoxhgpcwtsr`

The current Production public schema contains 28 base tables:
- 27 legacy financial/business tables
- `user_profiles`, the existing owner/operator identity bridge

Exact previously verified core counts include 7 accounts, 4 projects, 2 people, 2 agreements, 9 transactions, 13 journal entries, 26 journal lines, 1 project settlement, and 2 settlement allocations. Additional legacy test records include 2 party-loss ledger rows, 1 party-loss recovery link, and 1 settlement agreement snapshot. Several other legacy business tables currently have zero rows. These figures are a pre-cutover snapshot and must be freshly recounted immediately before any reset.

The two existing `user_profiles` rows map to real Auth users with legacy roles `owner` and `operator`. Preserve both profiles and both Auth users; map them to the new organization membership roles `organization_owner` and `operator` respectively.

## Reset draft

File: `supabase/release/production_test_data_reset_review.sql`

The draft:
- Truncates only the 27 enumerated legacy financial/business tables.
- Does not use `CASCADE`; unexpected external foreign keys cause a safe failure.
- Preserves `public.user_profiles`, `auth.users`, and Supabase-managed schemas.
- Uses a transaction and bounded lock/statement timeouts.
- Has not been executed.

Before running it, take a backup and prove that it can be restored to an isolated project. Pause application writes and re-run the row-count/FK inventory. Execute only after reviewing the exact target project and table list.

## Production-specific migration sequence

Implementation drafts now committed on `commercial-v2`:
- `supabase/release/production_cutover_01_control_plane_draft.sql` — guarded control-plane foundation plus one Mizan Doc organization, owner/operator membership mapping, settings, and a 14-day trial.
- `supabase/release/production_cutover_02_tenant_columns_draft.sql` — adds tenant scope to the 27 legacy tables only after verifying they are empty.
- `supabase/release/production_cutover_03_composite_foreign_keys_draft.sql` — adds tenant-aware composite FKs while preserving the original single-column FKs.
- `supabase/release/production_cutover_04_new_tenant_tables_draft.sql` — creates the 14 additional tenant tables based on the Development catalog.
- `supabase/release/production_cutover_05_new_table_indexes_draft.sql` — reproduces the required indexes, partial uniqueness, and idempotency constraints.
- `supabase/release/production_cutover_06_new_table_rls_and_grants_draft.sql` — adds tenant context helpers, RLS policies, and least-privilege grants for those 14 tables.
- `supabase/release/production_cutover_07_postflight_readonly.sql` — read-only postflight checks for tenant coverage, RLS, identity mapping, cross-tenant FK coverage, ledger integrity, SECURITY DEFINER grants, and remaining legacy rows.
- `supabase/release/production_cutover_08_legacy_rpc_trigger_review_readonly.sql` — read-only inventory of legacy financial RPC signatures, SECURITY DEFINER/search_path/grants, tenant helper definitions, trigger coverage, and views.
- `supabase/release/production_test_data_reset_review.sql` — reviewed reset draft, updated to restart the standalone journal-entry number sequence explicitly.

The Production Auth identity mapping was checked read-only:
- one existing `owner` profile maps to an existing Auth user;
- one existing `operator` profile maps to an existing Auth user.
The Phase 01 draft maps these to `organization_owner` and `operator` without creating or deleting Auth users. It intentionally does not grant either account platform-admin privileges.

The Development warehouse policy had a tautological organization comparison. The Production draft fixes it to compare the referenced project's organization to the warehouse's organization.

These SQL files are drafts and have not been run on Production or on a restored clone.

## Production-specific migration sequence

Do not replay either environment's migration history. Development and Production migration histories have no common prefix.

1. **Backup and clone rehearsal** — create a restorable backup and restore it to an isolated Supabase project. Run the read-only preflight there.
2. **Pause writes and reset legacy test data** — run the reviewed reset draft on the clone first; verify all 27 business tables are empty and both legacy profiles remain.
3. **Create control plane** — add organizations, organization_members, platform_admins, subscription_plans, subscriptions, billing_events, organization_settings, platform_audit_logs, invitation/payment support tables, and their policies/functions in dependency order. Seed only the required commercial plan catalogue; do not copy Development test organizations, memberships, billing events, or test subscriptions.
4. **Create Mizan Doc organization** — legal_name and display_name are both `Mizan Doc`, country `EG`, currency `EGP`, timezone `Africa/Cairo`. Create exactly one organization. Map the existing owner and operator Auth identities from `user_profiles`; do not create replacement login identities.
5. **Upgrade the 27 existing tables** — add `organization_id` using the new organization UUID, enforce NOT NULL, add organization-aware uniqueness/composite foreign keys, then validate all references. Because the legacy test rows are intentionally cleared first, the expected backfill count is zero; the migration must still assert zero nulls and fail closed if unexpected rows appear.
6. **Create the 18 new tenant-scoped tables** — use Development's current definitions as a reference, but generate Production-specific DDL from the live dependency graph and verify all FK targets and indexes.
7. **Views, RLS, RPCs, and grants** — create/update views with `security_invoker=true` where supported; apply organization and subscription access predicates; review every callable SECURITY DEFINER routine and its exact grants/search_path.
8. **Postflight** — verify table inventory, tenant coverage, RLS, cross-tenant denial, owner/operator/viewer behavior, subscription gates, invitation flow, payment webhook hardening, and clean empty-ledger state before the first customer transaction.

## Required stop conditions

Abort the cutover if:
- the backup cannot be restored;
- the production table inventory differs from the reviewed list;
- either Auth identity cannot be mapped unambiguously;
- any unexpected business rows remain after reset;
- any organization_id is null or any cross-organization FK exists;
- any callable financial RPC lacks organization and role checks;
- the postflight or security checks fail.

## Scope and current status

- User authorization to discard fictitious legacy financial/business data: **confirmed**.
- Organization legal/display name: **Mizan Doc / Mizan Doc**.
- Reset SQL draft committed, read back, and corrected for the standalone journal sequence: **yes**.
- Phase 01 control-plane draft committed: **yes**.
- Phase 02 tenant-column draft committed: **yes**.
- Phase 03 composite-FK draft committed: **yes**.
- Phase 04 14 new tenant tables draft committed: **yes**.
- Phase 05 new-table indexes draft committed: **yes**.
- Phase 06 new-table RLS/grants draft committed: **yes**.
- Phase 07 read-only postflight script committed: **yes**.
- Reset executed on Production: **no**.
- Production DDL/migrations executed: **no**.
- Backup restore rehearsal: **not yet verified**.
- Final production cutover: **not approved/executed**.


## Additional Development catalog review — 2026-12-01

- Queried live Development definitions for tenant helper functions, financial transaction/edit/cancel/posting RPCs, settlement/payment RPCs, unit-sale lifecycle functions, and commercial stock movement RPC.
- Confirmed the canonical tenant access helper checks the latest subscription row, active organization state, trial end, active period end, and seven-day past-due grace. Phase 06 helper was aligned to this behavior and its dependency order was corrected.
- Confirmed the financial write path is routed through `private.*` SECURITY DEFINER implementations and thin `public.*` wrappers; the idempotent 9-argument transaction function is executable by authenticated users, while the legacy 8-argument overload is not. The latter must not be used as the app's write path.
- Confirmed `reverse_transaction_journal` is not executable by authenticated clients directly; cancellation/edit functions invoke it from privileged function context after their own tenant and role checks.
- Found the public `prepare_project_settlement(uuid)` wrapper is not executable by authenticated users in Development. Its intended app invocation path must be confirmed (trusted Edge Function or another RPC) before carrying permissions into Production.
- Reviewed the live 14-table Development catalog: columns, constraints, indexes, and RLS policies. The Phase 04 draft was amended to include the exact Paymob duplicate-refund confirmation check. The warehouse policy tautology remains corrected in Phase 06.
- Development's actual invitation and commercial table policies use `private.current_organization_id()`, `private.has_financial_role()`, and subscription-aware access checks. New-table draft policies must continue to be compared to these exact live definitions during clone rehearsal.
- Phase 08 is diagnostic only; no legacy RPC definitions or grants have been applied to Production.


## Frontend and Edge Function release decision — 2026-12-01

- Live Supabase Edge Function inventory: Development has `send-organization-invitation` v11, `create-paymob-checkout` v23, and `paymob-webhook` v19; Production has no Edge Functions.
- Verified current frontend invitation path in `src/CommercialPortal.tsx`: create/accept/revoke are direct authenticated RPC calls and invitation details are copied for manual sharing. Email invitation Edge Function is not invoked by the UI.
- Paymob checkout was still exposed in the subscription UI despite the decision to defer payments. Updated `src/CommercialPortal.tsx` on `commercial-v2` to remove the checkout invocation, phone input/state, and checkout handler; plan comparison remains visible and the payment CTA is disabled with clear post-launch wording.
- Added `docs/MIZAN_DOC_EDGE_FUNCTION_RELEASE_MATRIX_2026-12-01.md` documenting which functions are not required for the first release and the later Paymob release gates.
- No Edge Functions were deployed to Production and no Paymob payment order was created.
- Source file was fetched back from GitHub and verified to contain no `startPaymobCheckout`, `checkoutPhone`, or `checkoutBusy` references. A full TypeScript/build run has not yet been performed.


## Production legacy SECURITY DEFINER findings — 2026-12-01

Supabase Security Issues reports 14 authenticated-callable `SECURITY DEFINER` functions in Production. A read-only catalog query confirmed that all 14 are in the exposed `public` schema, use an explicit `search_path=pg_catalog, public, pg_temp`, and do not mention `organization_id` in their bodies. They call the legacy `public.current_user_role()`, which itself is SECURITY DEFINER and reads `public.user_profiles` globally.

This is a tenant-isolation release blocker, even though the current Production has only two retained users. Those functions cannot be carried into a multi-organization SaaS release unchanged.

Development's migration sequence provides the intended hardening pattern:
- `20261123153417_restrict_legacy_global_role_helper.sql` revokes the legacy public role helper from authenticated clients.
- `20261123153838_wrap_legacy_role_helper_as_invoker.sql` moves the implementation to `private.current_user_role()`, where it derives the legacy-compatible role from the active organization membership; the public function becomes a SECURITY INVOKER wrapper.
- `20261123155335_move_tenant_financial_rpc_implementations_to_private.sql` moves sensitive implementations to `private` and replaces exposed public SECURITY DEFINER routines with invoker wrappers.
- `20261123154423_scope_financial_rpc_authorization_to_active_org.sql` adds record-level organization checks to financial RPCs.
- Later Development migrations add subscription gates, idempotency restrictions, and role separation.

Important: Development still has SECURITY DEFINER implementations in the non-exposed `private` schema, and some implementations call the tenant-aware `public.current_user_role()` invoker wrapper. That is intentional only when the wrapper resolves the active organization context. Do not mechanically revoke every authenticated SECURITY DEFINER call; preserve the exact Development wrapper/private implementation design and verify all grants.

Added diagnostic: `supabase/release/production_cutover_09_legacy_role_and_definer_gap_readonly.sql`.

Required next work:
1. Derive a Production-specific port of the tenant-aware role helper and RPC wrapper migration sequence from the exact Development definitions.
2. Include all Production business RPCs, not only the 14 flagged functions (e.g. project costs, unit sale lifecycle, owner capital, project closure, account opening balances).
3. Preserve the idempotent 9-argument transaction RPC and keep the 8-argument legacy overload unavailable to API roles.
4. Verify every exposed public wrapper is SECURITY INVOKER, no anon grants exist, private implementation grants are least-privilege, and each implementation validates the organization of every referenced record.
5. Execute only on a restored rehearsal clone after the tenant tables/columns/FKs are in place. No Production DDL/DML was performed.


## Latest continuation — RPC, trigger, frontend and CI review (2026-12-01)

- Added `docs/MIZAN_DOC_PRODUCTION_RPC_SECURITY_GAP_2026-12-01.md` with the exact 14 Production public SECURITY DEFINER functions executable by authenticated, the Development wrapper/private implementation pattern, trigger differences, views, and frontend RPC call graph.
- Confirmed Production has zero tenant-assignment triggers, while Development has tenant assignment triggers on the existing financial/real-estate tables. These must be part of the restored-clone rehearsal and Production-specific cutover.
- Confirmed Production's 5 views and Development's 6 views all currently report `security_invoker=true`; the additional Development view is `commercial_stock_balances`.
- Confirmed the frontend calls `prepare_project_settlement_v2` (not the older non-v2 routine), plus the settlement, payout, transaction, reservation deposit/refund, and closure payment RPCs listed in the RPC gap report.
- GitHub Actions build succeeded for latest documentation commit `66f0c4cbbad8c481b9e84e265be29d5ee6fa14a4` (run `46570339865`); install and application build steps completed successfully.
- No Production SQL changes were made. The tenant-aware RPC/trigger port remains blocked on a restored Production clone and cross-tenant negative tests.


### Phase 10 — tenant assignment triggers (draft only)

Created `supabase/release/production_cutover_10_tenant_assignment_triggers_draft.sql`. It ports the Development tenant-assignment trigger behavior to the Production release sequence, includes the fixed-allowlist parent lookup helper, and covers 28 existing/new financial and real-estate tables. The trigger role check uses the Phase 06 subscription-aware `private.has_financial_role` helper. A read-only Production schema check confirmed all legacy columns referenced by the trigger function exist. This phase has not been executed and must be rehearsed on a restored Production clone.


### Phase 01 preflight hardening

A further review found the Phase 01 partial-state guard originally checked only three control-plane tables while the script creates eight. The guard is now expanded to abort if **any** of the eight target tables already exists (`organizations`, `organization_members`, `platform_admins`, `subscription_plans`, `subscriptions`, `billing_events`, `organization_settings`, `platform_audit_logs`). This prevents `CREATE TABLE IF NOT EXISTS` from silently accepting a partially created or structurally divergent control plane. Draft only; not executed.


### Postflight diagnostics extended

Phase 07 now also reports missing/disabled tenant-assignment triggers across the 28 expected tables and inventories the six private tenant helpers required by the cutover. This remains read-only and is intended to run on the restored rehearsal clone after Phase 10.


## Execution addendum — Production cutover completed (2026-12-01)

This addendum supersedes the earlier preparation-only statements above.

- The user explicitly confirmed that all existing Production financial/project/accounting rows were fictitious test data and could be discarded. The reset was executed against Production project `vfjplrmaduoxhgpcwtsr`.
- Existing Auth identities and `user_profiles` were preserved. They map to the Mizan Doc organization as `organization_owner` and `operator`.
- The Mizan Doc organization, settings, memberships, subscription plan, and active 14-day trial are present.
- Tenant scope, composite integrity, subscription-aware authorization, RLS, RPC hardening, and tenant-assignment triggers were applied using reviewed Production-specific forward changes.
- All 41 tenant-scoped tables have RLS enabled; no null `organization_id` rows remain.
- Customer financial and real-estate tables are empty after the cutover and rollback-only smoke tests. No temporary smoke-test rows remain.
- General commercial inventory remains out of scope and its four tables remain absent.
- Production Edge Functions are deployed, but email and Paymob integrations are not considered operational until their secrets and end-to-end tests are verified.
- Supabase migration histories remain divergent. Do not run `supabase db push`, migration repair, or bulk replay of Development history against Production.
- This was a test-data reset and new-tenant cutover, not a public commercial launch approval. Auth email/redirect configuration, leaked-password protection, browser E2E, pricing approval, and platform-owner assignment remain separate gates.
