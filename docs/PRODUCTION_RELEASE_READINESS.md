> **Historical snapshot — superseded.** This document describes the pre-cutover state as of 2026-11-25 and is retained for audit history only. For the current Production state, use [MIZAN_DOC_PRODUCTION_ROLLOUT_STATUS_2026-12-01.md](MIZAN_DOC_PRODUCTION_ROLLOUT_STATUS_2026-12-01.md). Do not follow the old no-change/no-deploy instructions below as current status.\n\n---\n\n# Khaled Finance — Production Release Readiness

Last reviewed: 2026-11-25  
Target application branch: `commercial-v2`  
Production Supabase project: `vfjplrmaduoxhgpcwtsr`  
Development Supabase project: `buvaukrdvsxvfynwyoku`  
Cloudflare Pages project: `khaled-finance`

## Current release decision

**Do not promote `commercial-v2` to Production yet.** The Development and Production databases have different migration histories, different data sets, and materially different schemas. A straight replay of Development migrations or a direct branch merge is unsafe.

No Production database migration, financial-data change, merge, or Production deployment was performed during this review.

## Verified environment state

- The latest Preview deployment is commit `d6e99c793240cfb20ce59e1d8c42c91a31cf9a9c`, deployment `976b5dfc-2338-4a12-8615-8245ff2a1181`; build and deploy both succeeded.
- Preview alias: `https://commercial-v2.khaled-finance.pages.dev`.
- Production Cloudflare environment has `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, and `VITE_SUPABASE_PROJECT_REF` configured for the Production Supabase project. This configuration change does not itself deploy new code.
- The `main` branch still imports the legacy Supabase client. `commercial-v2` uses the guarded environment-specific client and organization-scoped fetch context. Production must not receive the new code until its database and authorization model are ready.

## Database drift and data preservation

### Migration histories

- Production has 63 recorded migrations.
- Development has 92 recorded migrations.
- The histories are not a simple prefix/suffix sequence. Development includes a schema-only legacy baseline and a new commercial control plane. Those baseline migrations create objects that already exist in Production and must not be replayed blindly there.

### The two databases do not contain the same financial data

Read-only counts from the reviewed core tables:

| Table | Production | Development |
|---|---:|---:|
| Projects | 3 | 3 |
| Accounts | 7 | 24 |
| People | 2 | 2 |
| Agreements | 2 | 1 |
| Transactions | 9 | 19 |
| Journal entries | 13 | 35 |
| Journal lines | 26 | 70 |
| Project settlements | 1 | 1 |

The primary-key set hashes differ for every compared table. Development is therefore not a data mirror of Production. **Never copy Development financial rows into Production.** The release must upgrade Production in place and preserve its own records and journal history.

### Schema differences confirmed

Development has tenant `organization_id` columns on legacy financial tables, tenant-aware foreign keys and RLS, organization/subscription control-plane tables, and newer accounting structures that are absent from Production.

Important terminology/field changes that require a data-preserving migration:
- `agreements.baba_profit_cut_pct` → `developer_profit_share_pct`
- `settlement_agreement_snapshots.baba_profit_cut_pct` → `developer_profit_share_pct`
- `settlement_allocations.baba_profit_cut` → `developer_profit_share`
- `projects.baba_loss_share_pct` → `legacy_developer_loss_share_pct`
- `project_closures.owner_profit_due` → `developer_profit_due`
- `project_closures.owner_capital_profit_due` and owner-capital ledgers/snapshots/payments are newer structures.

These renames are semantic as well as technical. Historical values and approved settlement records must remain unchanged; old `party_type='owner'` rows must remain readable/payable where the new model expects `developer`.

## Identity and organization migration

Production currently has two legacy profiles: one `owner` and one `operator`; both map to existing Auth users. The commercial model needs one organization with:
- legacy `owner` mapped to `organization_owner`;
- legacy `operator` mapped to `operator`;
- every existing Production financial row assigned to that same organization before tenant RLS is enabled.

Organization legal/display names must be confirmed before creating the Production organization. Do not create duplicate organizations based on Development test/onboarding records.

Development currently has two test organizations. Only one has the current Development financial dataset; the other has no accounts, transactions, or journal entries. These test organizations are not a template for Production and must not be copied.

## Required forward-only Production cutover sequence

1. **Preflight and freeze:** obtain and verify a restorable Production backup; agree on a short maintenance window and stop financial writes during cutover.
2. **Create the Production control plane:** add organizations, memberships, subscription plans/subscriptions, settings, invitations, and audit objects using a Production-specific migration. Create exactly one organization for the existing Production ledger after the legal/display names are confirmed. Map the two existing Auth users to their legacy roles.
3. **Tenant backfill:** add nullable `organization_id` columns to all required legacy tables; backfill parent records first and dependent rows second. Do not alter transaction amounts, journal lines, status, IDs, or timestamps.
4. **Backfill assertions:** require zero null organization IDs, zero cross-organization references, zero orphaned references, unchanged row counts, unchanged journal debit/credit totals, and unchanged account balances before enforcing constraints.
5. **Tenant integrity:** add composite organization-aware foreign keys, indexes, triggers, RLS policies, active-organization resolution, and organization-scoped authorization. Verify that an authenticated user from another organization sees zero records and cannot mutate any record.
6. **Accounting feature delta:** apply reviewed forward migrations for owner capital, updated settlement allocations, developer share terminology, unit-sale refunds/cancellations, and atomic project closure. Preserve legacy approved records and reversals.
7. **Function hardening:** replace/route every financial SECURITY DEFINER entry point through organization-aware authorization. The current Production set of 14 authenticated-callable SECURITY DEFINER functions uses legacy role checks and does not contain the new tenant guard; fixed search paths and login checks alone are not sufficient for multi-tenant isolation.
8. **Application release:** update the Production branch to the verified commercial client only after database gates pass; confirm Production environment variables at build time and confirm the deployed bundle points to the Production project ref.
9. **Acceptance tests:** test owner, accountant/operator, and viewer permissions; onboarding, invitation, subscription expiry, partial transfers, reversals, settlement, unit receipts/refunds, audit trail, and project closeout. Reconcile a before/after ledger snapshot.
10. **Go-live:** deploy during the approved window, run smoke tests, verify logs/advisors, and retain the previous deployment and backup for rollback.

## Security findings

- Production's 14 reviewed `SECURITY DEFINER` functions are executable by `authenticated`, not by `anon` or `PUBLIC`. They have a fixed `search_path`, check authentication, and contain legacy role logic. They do **not** enforce the commercial active-organization guard; do not expose the commercial client against these functions unchanged.
- Production Supabase Auth leaked-password protection is disabled. Enable compromised-password checks in Auth settings before public onboarding.
- Development advisor reports RLS disabled on `private.account_opening_balance_reversals`. A direct-access check found no SELECT/INSERT privileges for `anon` or `authenticated`, and `anon` has no USAGE on the `private` schema; direct client access is currently blocked by ACLs. Still, enable RLS in a reviewed migration as defense in depth, without adding broad client policies.
- Development's `private.project_cash_opening_balance_reversals` has RLS enabled and no policies; that is fail-closed for direct client access.

## Release gates still open

- Confirm Production organization legal name and display name.
- Prepare and rehearse the Production-specific tenant backfill and forward-only migration set against a fresh Production backup/restore clone.
- Complete a full function-by-function tenant authorization review and regression tests.
- Enable leaked-password protection.
- Verify restore and rollback procedures.
- Obtain explicit approval before any Production database migration, merge, or Production deployment.

## Read-only ledger integrity checks

A focused read-only consistency pass was run against both Production and Development:
- Posted journal entries with debit/credit imbalance over EGP 0.01: **0** in each environment.
- Posted journal entries without journal lines: **0**.
- Active transactions without a posted journal entry: **0**.
- Journal lines referencing a missing account: **0**.
- Journal lines referencing a missing journal entry: **0**.
- Accounts missing `normal_balance`: **0**.

These checks are a useful baseline, not a substitute for full account-by-account balance reconciliation, a backup restore rehearsal, or business acceptance testing.

## Exact tenant-schema delta confirmed from live catalogs

A second catalog-only comparison established the migration scope more precisely:

- Production currently has **zero** `organization_id` columns on its public tables.
- Development has `organization_id` on **39** public tables.
- **27** of those tenant-scoped tables already exist in Production and need an in-place, data-preserving tenant-column/backfill/constraint/RLS upgrade.
- **12** tenant-scoped tables exist in Development but not Production and require separate create-table migrations after their dependencies are introduced:
  - `billing_events`
  - `organization_invitations`
  - `organization_members`
  - `organization_settings`
  - `project_owner_capital_closure_payments`
  - `project_owner_capital_movements`
  - `settlement_owner_capital_snapshots`
  - `subscriptions`
  - `unit_reservation_deposit_application_reversals`
  - `unit_sale_cancellations`
  - `unit_sale_refunds`
  - `unit_sale_reservation_links`
- Development has **59** composite tenant foreign-key constraints named with the `tenant_*` convention. Production has none of this tenant FK layer.

This confirms the Production upgrade is not just “add organizations and backfill a column”: it requires a coordinated dependency graph across 27 existing tables plus 12 new tables, followed by tenant-aware constraints and RLS. Create parent tables and parent organization records first; backfill parent financial entities before dependent rows; add composite foreign keys only after all backfill assertions pass.

## Production-specific migration design constraints

- Do not use Development's recorded migration sequence as a Production migration sequence. Build a new, forward-only Production release set from the actual Production catalog.
- Prefer additive nullable columns and new tables first. Backfill in bounded batches while financial writes are frozen; only then enforce `NOT NULL`, unique constraints, and composite FKs.
- Do not use a broad default organization ID in a schema migration. The organization ID must be supplied from a reviewed cutover mapping after the Production organization is created and existing Auth users are mapped.
- Preserve original single-column foreign keys until composite tenant FKs have been validated and the application has been cut over; remove redundant legacy constraints only in a later cleanup release.
- Keep the new tenant model fail-closed during cutover: no user should gain access to records merely because an organization row or membership row was created.
- New owner-capital and unit-sale tables must be added only with their full dependencies, policies, indexes, grants, and RPC implementations. Do not create empty placeholder tables just to make the application start.

## Legacy-field preservation checks (Production, read-only)

Before designing the rename migration, the current Production rows were checked:
- `agreements`: 2 rows; both have a populated legacy developer-share percentage; neither is outside 0–100.
- `settlement_agreement_snapshots`: 1 row; legacy share populated and within 0–100.
- `projects`: 3 rows; all have a populated legacy loss-share percentage and all are within 0–100.
- `settlement_allocations`: 2 rows, one `investor` and one `owner`; both have the legacy share field populated.
- `project_closures`: 0 rows, so there is currently no historical closure row to transform in Production.

Migration consequence: the rename must preserve all existing percentage values exactly. The existing `party_type='owner'` allocation must not be silently dropped or treated as an investor allocation; the release must provide an explicit compatibility mapping for the new developer-share model while preserving historical settlement interpretation. No value updates or renames have been applied.

## Final-closure preview implementation and remaining acceptance

The `commercial-v2` UI now provides a read-only pre-confirmation closure preview for investor principal and remaining profit by person, owner principal, developer share, owner-capital profit, selected cash account, project-funds balance, funding shortfall, and expected total cash outflow. The latest UI change also breaks the developer share down by each investor using `settlement_allocations.developer_profit_share`, and blocks confirmation unless the sum matches the separate aggregate developer allocation within EGP 0.01. The preview is informational and expires after two minutes; the final database RPC remains authoritative and revalidates inside one atomic transaction. This UX implementation replaces the earlier missing-preview blocker, but commercial acceptance is still blocked until CLOSE-09, CLOSE-12, and CLOSE-13 pass with controlled test data, including stale-balance and rollback cases. Do not split payout and closure into separate database transactions.

## Automatic closure principal-funding correction

A review of the Development closure RPC found that principal-return routines require `project_funds` as their source, while the selected closure cash/bank account can hold the actual available funds. Migration `20261125160000_fix_project_closure_capital_funding.sql` now tops up only the shortfall from the selected project cash/bank account into `project_funds` before investor and owner principal withdrawals. It uses deterministic idempotency request IDs and remains inside the same atomic database transaction. The migration was applied to Development only and verified by inspecting the deployed function definition and execute grants (`authenticated=true`, `anon=false`). This is not yet production-tested; CLOSE-11 in the acceptance plan is mandatory on a restored Production clone.

## Commercial acceptance test plan

A dedicated test matrix is maintained at `docs/PRODUCTION_ACCEPTANCE_TEST_PLAN.md`. It covers authentication and tenant isolation, role enforcement, ledger integrity, partial transfers, idempotency, reversals, investor/owner settlement rules, atomic project closure, reporting, responsive UI, backup restore, and production sign-off. Execute it only against isolated Development fixtures or a restored Production clone; never against live Production financial records.

## Operator preflight artifact

A read-only SQL preflight script is now maintained at `supabase/release/production_preflight_readonly.sql`. It inventories migrations, tenant-column coverage, RLS, profiles, core row counts, journal integrity, legacy settlement fields, posted-only account balances, SECURITY DEFINER grants, foreign keys, and RLS policies. It contains no DDL or DML and is intended to be run against a restored Production clone before and after each release phase.

The script's catalog assumptions were checked against live Production in read-only queries: `supabase_migrations.schema_migrations` exists; Production currently has 28 public base tables, 58 public RLS policies, 66 public foreign keys, 21 public SECURITY DEFINER functions, zero `organization_id` columns, and 7 accounts.


## Latest UI and preview work (25 November 2026)

- Sidebar navigation now clears nested selections when switching modules. Project, real-estate, people, agreements, settlements, accounts, transactions, journal, reports, completed archive, and profit-detail screens open at their index/list view; selecting a record shows its focused detail view with a return action.
- Focused record views have separate styling and contextual headings; list counters and list-only controls are hidden while a record is selected.
- Test records remain in the database. Operational filtering now excludes test projects and their transactions from the dashboard, transaction list, journal, agreements, completed archive, and profit reports. No audit or financial rows were deleted.
- PostgREST embeds in the settlement, journal, archive, and profit-detail paths now use explicit tenant-scoped foreign keys to avoid ambiguous single-column versus composite tenant relationships.
- Removed the redundant transaction-form warning about there being no non-test project; project selection and server-side validation remain in place. The exact quoted “hidden test records” notice was not present in the inspected source files.
- Direct dependency versions are pinned, Wrangler is pinned to 4.168.0, and `wrangler.jsonc` explicitly enables Worker previews while leaving Production disabled.
- Reusable migration safety check `scripts/check-migration-safety.mjs` runs as the `prebuild` step and in the Commercial v2 workflow. Cloudflare Worker build `033b2e9` completed successfully: 22 migrations checked, migration safety passed, TypeScript/Vite build passed, and `wrangler preview` completed successfully. No Production deployment occurred.
- The GitHub Actions jobs observed during this work terminated with `runner_id=0` and empty step arrays; the runner never started. This is an Actions runner/availability blocker, not a reported failed code step. Restore GitHub Actions runner availability before treating GitHub checks as green.
- Latest fully successful Pages Preview at this checkpoint is `https://6691a05b.khaled-finance.pages.dev` (branch `commercial-v2`, commit `b430ee1`). A newer Pages deployment for commit `033b2e9` is building; the Worker build for that commit is already successful.


## Verification update — 2026-11-30

This section supersedes the older Preview deployment identifiers above; the historical Production database and migration blockers remain applicable.

### Latest Development Preview

- Latest verified Preview commit: `19bc39a5943688d9a35074547cf773856ec4f973`.
- Cloudflare Preview deployment: `22adf27c-e353-46ec-96b7-0fcb8641e4f5`.
- Preview URL: `https://22adf27c.khaled-finance.pages.dev`.
- Cloudflare queued, initialize, clone, build, and deploy stages all completed successfully.
- The latest UI change translates Paymob pending-session and failed-attempt conflicts into actionable Arabic messages. It does not change Production.

### Current Paymob readiness

- Development `create-paymob-checkout` is ACTIVE, version 10, with JWT verification enabled.
- Development `paymob-webhook` is ACTIVE, version 6, with provider HMAC verification; webhook JWT verification is intentionally disabled because Paymob is the caller.
- The callback remains `https://buvaukrdvsxvfynwyoku.supabase.co/functions/v1/paymob-webhook`.
- Paymob test credentials have not been configured and no sandbox end-to-end payment has been performed.
- No real payment has been performed and no money has moved.
- A verified callback is the only activation source; the browser redirect is not trusted.
- The checkout guard prevents opening a second session while a valid pending session exists, including a pending order with a recorded failed attempt.
- A distinct second successful Paymob transaction against an already-succeeded order is not automatically refunded. It is currently acknowledged without extending the subscription again; a dedicated duplicate-charge review/alert and refund operating procedure remain open before live payments.

### Current Development security advisor

- `private.project_cash_opening_balance_reversals` has RLS enabled and no policies. It is intentionally fail-closed and must not receive broad client policies just to clear an informational warning.
- `public.admin_activate_subscription` is callable by authenticated users as SECURITY DEFINER, but is intentionally restricted by its platform-owner authorization check and audit note. Do not revoke without replacing the admin UI flow.
- Supabase Auth leaked-password protection remains disabled. Enable it in the Development project and later in Production before public onboarding.
- Health advisor currently reports no lints.

### Remaining go-live gates

1. Complete Paymob sandbox tests: success, decline, pending, retry, delayed success, duplicate callback, wrong amount/currency/order/integration, invalid HMAC, and session expiry.
2. Add duplicate-success charge review/alert and document the manual refund/chargeback workflow before enabling live mode.
3. Configure and verify a branded transactional email sender, including signup confirmation, password reset, and invitation delivery.
4. Enable leaked-password protection and verify redirect URLs, allowed origins, and email templates on the intended production domain.
5. Publish reviewed Terms of Service, Privacy Policy, cancellation/refund policy, support contact, and company/legal identity before accepting customers.
6. Run the acceptance test plan with separate owner, operator/accountant, and viewer accounts in an isolated tenant; record evidence.
7. Reconcile and isolate Development test records; never copy Development financial data into Production.
8. Finish the Production-specific schema/tenant migration rehearsal against a restorable Production clone, verify backup restore, and prepare rollback.
9. Obtain explicit approval before any Production migration, merge, live Paymob configuration, or Production deployment.

**Release decision remains: NOT APPROVED for Production or live payments.** The Preview build is deployed successfully, but this does not prove end-to-end payment, Production migration safety, legal readiness, or operational support readiness.

## Verification update — 2026-12-01 (latest)

This section supersedes the older Preview, CI, and Paymob alert status above. The Production database drift and cutover blockers remain unchanged.

### Current Development Preview and CI

- Latest commercial-v2 commit reviewed: 2b0afc138e3a7b293a15531eb14acf88e3b9cd9e.
- Latest Cloudflare Pages Preview: https://6f4ccf39.khaled-finance.pages.dev; deployment stage is success.
- GitHub Actions build workflow 46548205586: success.
- Commercial v2 checks workflow 46548205656: success. Migration-safety, production dependency audit, TypeScript/production build, and Mizan Doc metadata verification all passed.
- No Production migration, merge, or Production deployment was performed.

### Updated Development security review

- The only current Supabase Security Advisor finding is auth_leaked_password_protection (WARN). The current Free project tier does not expose the setting needed to enable this control; retain it as a documented onboarding limitation and revisit before public customer onboarding.
- private.project_cash_opening_balance_reversals now has an explicit deny-all policy for anon and authenticated; the earlier no-policy advisor warning has cleared. Do not add client access policies.
- Paymob duplicate-alert data remains inaccessible through direct client table grants and a deny-all RLS policy. Public RPC wrappers are SECURITY INVOKER; implementations live in private as SECURITY DEFINER with platform-owner checks. anon cannot execute these RPCs.
- Performance Advisor currently reports unused indexes only (96 informational findings in the latest snapshot). Do not mass-drop them: this Development database has low test traffic and several indexes support foreign keys, tenant filters, reversals, and expected production workloads. Review only with query plans and workload evidence.

### Paymob subscription workflow — current status

- Development checkout and webhook functions are deployed and configured for test mode, but Paymob Sandbox credentials are not configured.
- No Sandbox end-to-end payment has been performed and no payment has been collected.
- No live credentials, live mode, or real refunds have been used.
- Duplicate callback replay and distinct second successful capture handling are implemented. A distinct duplicate capture creates an admin review alert and does not extend the subscription a second time.
- Admin alert workflow tests: 5/5 pass. Callback replay versus distinct duplicate capture tests: 3/3 pass. Additional guardrail tests: 4/4 pass (invalid state transition, short review note, premature refund confirmation, and refund amount exceeding duplicate capture are rejected).
- Development SQL validation documentation now records 149 passing assertions across the tracked suites. These are rollback-only/synthetic checks; they are not a substitute for Paymob Sandbox callback roundtrip.
- Manual refund handling remains deliberate: an operator verifies the refund in the Paymob merchant dashboard, then records its provider reference and amount. The application does not initiate a refund API call.

### Remaining release blockers

1. Configure Paymob Sandbox credentials as Development Edge Function secrets, then complete the full provider roundtrip and negative-case matrix before enabling any live payment mode.
2. Confirm Production organization legal/display names and map the existing owner/operator identities.
3. Prepare and rehearse the Production-specific forward-only schema/tenant upgrade against a restorable Production backup clone; preserve every Production financial row and journal.
4. Complete function-by-function tenant authorization review and role/tenant isolation regression on the Production clone.
5. Verify backup restoration, rollback, email sender and templates, legal policies, support contact, and customer onboarding.
6. Obtain explicit approval before any Production migration, merge, live Paymob configuration, or Production deployment.

**Release decision: NOT APPROVED for Production or live payments.** Development build, migration-safety, and frontend CI checks are green; provider E2E, Production migration rehearsal, and operational/legal gates remain open.
### Paymob Sandbox operator setup guide — 2026-12-01

- Added `docs/commercial/PAYMOB_SANDBOX_SETUP.md` with the exact environment variable names read by the deployed Development Edge Functions, the Development callback endpoint, the Sandbox-only boundary, and the required provider test matrix.
- Exact custom secret names: `PAYMOB_SECRET_KEY`, `PAYMOB_PUBLIC_KEY`, `PAYMOB_INTEGRATION_IDS` (or the supported singular `PAYMOB_INTEGRATION_ID`), `PAYMOB_HMAC_SECRET`, and `PAYMOB_MODE=test`.
- The guide does not contain credentials. No secret values were read, changed, or printed. No Sandbox payment was initiated.
- Supabase Edge Function secrets must be added by an authorized project administrator in the Development dashboard. This connected tool session does not expose a safe secret-write/readback operation, so secret configuration is still pending the administrator's action.

## Verification update — 2026-12-01 (current checkpoint)

This section supersedes older preview identifiers and older Paymob duplicate-alert descriptions above. Production migration/data-preservation blockers remain open.

### Current code and preview

- Current reviewed branch commit: `86d3e1a4ed902907d72ed8ab44bc6fb836548c17`.
- Cloudflare Pages Preview for this commit: `https://9713e2fe.khaled-finance.pages.dev`; latest observed deployment stage: `active` (not yet confirmed successful).
- The immediately preceding commit `4d9cd18dd18d9b2792400f8141993bd0340bc0d1` has successful Cloudflare Preview deployment and successful GitHub build and Commercial v2 checks.
- For the current commit, migration-safety has completed successfully; frontend/build jobs were still running at the latest status check. Do not describe the current commit as fully CI-green until those jobs finish.
- The latest documentation correction marks the original unresolved duplicate-charge paragraph as historical and superseded by the later implemented alert and review workflow.

### Current Development Paymob function deployment

- `paymob-webhook`: ACTIVE, version 11, `verify_jwt=false` for provider callbacks; HMAC verification is implemented in the function.
- `create-paymob-checkout`: ACTIVE, version 15, `verify_jwt=true`.
- Development callback: `https://buvaukrdvsxvfynwyoku.supabase.co/functions/v1/paymob-webhook`.
- Paymob Sandbox credentials remain unconfigured. No provider Sandbox round-trip or payment collection has occurred. Keep `PAYMOB_MODE=test`; do not enable live mode.
- Duplicate callback replay and distinct second-capture alert/review behavior are implemented and have rollback-only Development regression evidence documented above. Refund execution remains manual and requires provider-side verification.

### Work still required before Production

1. Finish current-commit CI and Preview deployment verification.
2. Complete provider Sandbox checkout/webhook round-trip and negative-case matrix once credentials are configured by the project administrator.
3. Build and rehearse a Production-specific forward-only migration set against a restorable Production clone; do not replay Development migration history or copy Development financial rows.
4. Complete the tenant/function authorization review, role-isolation tests, backup restore and rollback rehearsal.
5. Complete legal, email, support, and customer-onboarding requirements.
6. Obtain explicit approval before any Production migration, merge, live payment configuration, or Production deployment.

**Release decision remains: NOT APPROVED for Production or live payments.** No Production resources were changed in this checkpoint.


## Live catalog refresh — 2026-12-01

A new read-only catalog query was run against the current Development and Production projects after the latest Preview build. This snapshot supersedes older raw catalog counts in this document; it does not change the release decision.

| Catalog measure | Production | Development |
|---|---:|---:|
| Recorded Supabase migrations | 63 | 119 |
| Public base tables | 28 | 50 |
| Public base tables with RLS enabled | 28 | 50 |
| Public RLS policies | 58 | 74 |
| Public foreign-key constraints | 66 | 208 |
| Public tables with `organization_id` | 0 | 45 |
| Public SECURITY DEFINER functions | 21 | 8 |

Interpretation and safeguards:

- Production still has no tenant-scoped public tables, while Development has 45. The gap has grown as Development's schema evolved; it is not evidence that Production can safely replay the Development migration list.
- All currently counted public base tables have RLS enabled in both environments. RLS enabled is not equivalent to correct tenant isolation; Production still has no `organization_id` layer.
- The 21 Production public SECURITY DEFINER functions are a total catalog count, not a claim that all 21 are authenticated-callable. The earlier review of 14 authenticated-callable legacy financial functions remains the relevant authorization-review scope until a fresh per-function ACL inventory is completed.
- Development's public SECURITY DEFINER count is 8; implementations intentionally moved into the private schema are not included in this public-schema count.
- Development Security Advisor currently reports only the leaked-password-protection warning; Health Advisor reports no lints. The leaked-password setting is unavailable on the current Free project tier and remains a documented onboarding limitation.
- Development Edge Functions remain ACTIVE: `create-paymob-checkout` version 15 with JWT verification enabled, and `paymob-webhook` version 11 with JWT verification disabled for provider callbacks.
- No database writes, migrations, financial data changes, Production deployments, or Production configuration changes were made during this catalog refresh.

The migration count difference (63 versus 119) and tenant-schema difference reinforce the existing requirement: design and rehearse a Production-specific forward-only upgrade against a restorable Production clone, never replay Development migration history wholesale.


## Production SECURITY DEFINER ACL inventory — 2026-12-01

A fresh read-only function/ACL inventory was run against Production:

- 21 functions in the `public` schema are marked `SECURITY DEFINER`.
- 14 of the 21 are executable by `authenticated`.
- 0 of the 21 are executable by `anon`.
- 7 of the 21 are executable only by the database owner in the observed ACL snapshot.
- The authenticated-callable set includes legacy role-based financial operations such as settlement approval/preparation, transaction recording/edit/cancellation, project closure, investor/owner payout and reversal, account creation, and unit reservation receipt/refund operations.
- The callable role helper `current_user_role()` is itself `SECURITY DEFINER`; it reflects the legacy single-organization role model and does not establish active-organization membership.
- The authenticated-callable functions use a fixed search path in the inspected definitions, but their authorization is not equivalent to the Development active-organization guard. Keep Production isolated from the commercial multi-tenant client until each callable function is migrated or safely wrapped with organization-scoped authorization.
- This inventory counts schema functions and effective EXECUTE privileges. It does not certify each function's business logic or tenant isolation; a function-by-function review and negative cross-tenant tests remain mandatory.

The user confirmed on 2026-12-01 that the financial records entered so far are synthetic/test data, not real financial records. This reduces the business-data sensitivity of test planning, but it does not remove the need for explicit approval before Production schema changes or deployment, nor the need to protect authentication, account access, and application integrity.

### Latest Preview verification

- Commit `2cc742cb8fb22a89fb265bf68ec97d6f584f1988` completed GitHub Build and Commercial v2 checks successfully.
- Migration safety and frontend build checks completed successfully.
- Cloudflare Preview deployment for the commit was still active at the last deployment poll; use the deployment status as the source of truth before describing this specific commit as deployed successfully.
- The preceding stable Preview `https://334d46d6.khaled-finance.pages.dev` (commit `85fd605cca1fba618961cc62657be4240d806ee2`) is confirmed successful.

No Production database or deployment changes were made during this review.


## Release acceleration checkpoint — 2026-12-01

### Latest verified Preview

- Commit: `d06bad7b4234985632f533165a10e8bdf0df3124`
- Cloudflare Pages Preview: `https://9053d8d5.khaled-finance.pages.dev`
- Cloudflare deployment stage: `success`
- GitHub Build Khaled Finance: `success`
- GitHub Commercial v2 checks: `success` (both observed runs)
- Migration-safety and frontend build: `success`

### Exact Production function authorization inventory

The current catalog query identifies 21 public SECURITY DEFINER functions, of which 14 are executable by `authenticated`. For all 14 authenticated-callable functions below, the catalog definition contains no `organization_id` reference and no `active_organization` reference. They rely on the legacy owner/operator role model (or, for `current_user_role()`, expose that role helper).

| Function | Authenticated EXECUTE |
|---|---|
| `approve_project_settlement(uuid)` | Yes |
| `cancel_transaction(uuid,text)` | Yes |
| `close_project_after_reconciliation(uuid,uuid,date,text)` | Yes |
| `create_account_with_opening_balance(...)` | Yes |
| `current_user_role()` | Yes |
| `edit_transaction(...)` | Yes |
| `prepare_project_settlement_v2(uuid)` | Yes |
| `record_and_post_transaction(...,uuid)` | Yes — 9-argument idempotent overload |
| `record_investor_settlement_payment(...)` | Yes |
| `record_project_owner_closure_payment(...)` | Yes |
| `record_unit_reservation_deposit(...)` | Yes |
| `record_unit_reservation_deposit_refund(...)` | Yes |
| `reverse_investor_settlement_payment(uuid,text)` | Yes |
| `reverse_project_owner_closure_payment(uuid,text)` | Yes |

The 8-argument legacy `record_and_post_transaction` overload and internal posting/reversal helpers are not executable by `authenticated` in the observed catalog. Do not grant them broadly. Before commercial multi-tenant release, migrate or wrap the 14 callable entry points with verified organization membership and object ownership checks, then test cross-tenant reads/writes and RPC invocation as owner/operator/viewer.

### Fastest safe route to market

1. Keep the latest Preview as the candidate build; do not merge/deploy Production yet.
2. Freeze feature work except launch-blocking fixes; run focused smoke tests for sign-in, tenant onboarding, invitations/roles, subscription/trial states, project/account/transaction flows, settlement/closure, audit trail, and billing webhook.
3. Produce a Production-only forward migration plan and a restorable clone rehearsal. Do not replay Development migration history (119 vs 63 recorded migrations) or copy Development data.
4. Resolve all 14 authenticated-callable legacy function authorization paths and test negative cross-tenant access.
5. Complete Paymob Sandbox end-to-end checkout and signed webhook test. No live charge until the Sandbox test matrix passes.
6. Run backup restore and rollback rehearsal, then request explicit Production release approval.

**Current release gate: Preview candidate passes CI and Cloudflare deployment. Production release remains blocked by tenant authorization/migration parity and unverified Paymob Sandbox round-trip.** No Production changes were made.


## Migration ordering and latest CI checkpoint — 2026-12-01

- A repository-wide scan of all 170 SQL migration files found four duplicate version prefixes across two pairs of files.
- Renamed the four files to unique timestamp prefixes while preserving their SQL contents:
  - `20261125041000_add_owner_safe_opening_balance_reversal.sql` → `20261125041001_add_owner_safe_opening_balance_reversal.sql`
  - `20261125041000_allow_owner_delete_unused_archived_accounts.sql` → `20261125041002_allow_owner_delete_unused_archived_accounts.sql`
  - `20261129140000_run_project_plan_guard_after_tenant_assignment.sql` → `20261129140001_run_project_plan_guard_after_tenant_assignment.sql`
  - `20261129140000_set_three_users_for_all_subscription_tiers.sql` → `20261129140002_set_three_users_for_all_subscription_tiers.sql`
- Re-scanned all 170 SQL migration files: no duplicate version prefixes remain.
- GitHub Build Khaled Finance passed on commit `b71540a45230b67232cd5a578e79c7c28a56fa92`.
- Both Commercial v2 check runs observed for that commit passed, including migration-safety and frontend build/dependency audit.
- The corresponding Cloudflare Preview deployment was still reporting `active` at the last status poll; do not treat it as successful until Cloudflare reports `success`.
- Production remains unchanged. These timestamp renames are source-control hygiene only; no migration was applied to either Supabase project.


## Latest Development security and billing runtime check — 2026-12-01

Read-only checks on Supabase Development project `buvaukrdvsxvfynwyoku`:

- Security Advisor: one warning only — leaked-password protection is disabled. No other Security Advisor findings were returned.
- Health Advisor: zero lints.
- Edge Function `create-paymob-checkout`: ACTIVE, version 15, JWT verification enabled.
- Edge Function `paymob-webhook`: ACTIVE, version 11, JWT verification disabled as required for provider callbacks; the handler must continue enforcing HMAC verification and event validation.
- These deployment/version facts do not prove that Paymob test secrets are configured or that a real Sandbox round-trip succeeded. The Sandbox test remains an open launch gate until a test checkout and signed callback are observed.
- No Supabase schema changes or financial data changes were made during this check.
- Leaked-password protection is an account-plan limitation on the current Free plan; keep it as a documented residual security warning and compensate with strong password policy, verified email, and rate limiting where configured. Do not claim the warning is resolved.

### Production migration parity remains a hard blocker

Development has 119 recorded migrations while Production has 63. The Development chain includes the commercial control-plane, organization context, tenant-scoped financial RLS/RPC, invitations, subscription entitlement, owner-capital, and Paymob lifecycle work. Production has not received those changes. Do not replay the Development chain wholesale; build a separately reviewed forward-only Production migration set and rehearse it on a restorable clone.


## Tenant-schema verification — 2026-12-01 (read-only Development review)

A focused catalog review was run against Development after the migration-history comparison. This is evidence about the Development schema only; it does not authorize or imply a Production migration.

- All 45 public base tables carrying `organization_id` declare that column NOT NULL. The earlier catalog query also returned `commercial_stock_balances` because it is a view, not a base table; its projected `organization_id` is naturally nullable in information_schema and is not a nullable tenant key on a stored table.
- Six public views were inspected. All six have `security_invoker=true`; none grants SELECT to `anon`. Five are SELECT-accessible to `authenticated`; `commercial_stock_balances` is not directly SELECT-accessible to either API role in the observed ACL snapshot.
- The tenant schema contains organization-scoped composite foreign keys linking important financial relationships, including transaction-to-account/project/person, journal-line-to-account/journal-entry, settlement allocations/payments, project closure payments, unit sale/receipt/refund, reservation deposits/applications, and inventory movements to products/warehouses/projects. These constraints prevent cross-organization references even when record IDs are known.
- Read-only inspection confirmed the Development tenant schema is materially more complete than the Production schema snapshot (45 tenant-scoped public base tables in Development; zero in Production).
- No database writes, migrations, financial data changes, secret reads, or Production actions were performed during this review.

### Interpretation and remaining verification

- The Development tenant foundation has stronger structural safeguards than a simple `organization_id` column: NOT NULL tenant keys, organization-scoped composite FKs, RLS policies, and invoker-secured views.
- This catalog check does not prove every RLS policy or every SECURITY DEFINER RPC is correct. Continue the function-by-function authorization review and negative cross-tenant tests before release.
- The Production upgrade must be designed against the actual Production schema and rehearsed against a restorable Production clone. Do not apply Development migrations wholesale, and do not invent tenant backfill mappings for existing Production financial rows.
- Release remains NOT APPROVED for Production or live Paymob payments. Explicit approval is still required before any Production migration, merge, or deployment.


## Authenticated SECURITY DEFINER function inventory — 2026-12-01

A read-only Development catalog inventory enumerated the SECURITY DEFINER functions executable by `authenticated`. The review is an inventory and targeted guard inspection, not a full line-by-line security certification.

Targeted checks:
- `private.create_customer_organization` requires an authenticated, email-confirmed account, validates organization names, and creates the owner membership and trial subscription in one function transaction. The unique partial index `one_active_owned_organization_per_user` enforces one active owned organization per user under concurrency.
- `private.accept_organization_invitation` requires a verified email matching the invite, an active organization, a non-expired/unrevoked/unaccepted invitation, and rejects an existing membership before accepting.
- `private.reverse_project_owner_capital_movement` requires authentication, selects the movement only within `private.current_organization_id()`, and delegates to the guarded capital-movement posting function.
- The primary financial authorization helpers require a verified active organization context, active financial subscription access, and an allowed organization role. Record-scoped financial operations additionally compare the record's organization with the current organization.
- In the observed Development ACL snapshot, authenticated had no EXECUTE on these SECURITY DEFINER functions through anon; anon had no EXECUTE on any of the inventoried functions.

Important limitation:
- This inspection does not establish whether the `private` schema is included in the project's PostgREST exposed-schema configuration, and it does not prove every callable wrapper/function is safe. Confirm API schema exposure and continue per-function wrapper and negative cross-tenant authorization tests before production release.
- No SQL writes, data changes, migrations, or Production operations were performed.

Preview verification:
- Commit `356b0c1f0817ae0b50f6cee11bf429347cde28e9` completed both GitHub workflows successfully: Build Khaled Finance and Commercial v2 checks.
- Cloudflare Pages Preview deployment `84e01b70-63f6-4499-b35f-945a6be0d943` reached `deploy: success`.
- Preview URL: https://84e01b70.khaled-finance.pages.dev


## Private-schema privilege and helper-function review — 2026-12-01

Further read-only Development checks established:
- `private` schema USAGE: denied to `anon`, granted to `authenticated`; `public` remains available to API roles as expected.
- Across public/private schemas, 51 SECURITY DEFINER functions are executable by `authenticated`; zero are executable by `anon` in the observed ACL snapshot. All 51 are in `private`.
- The private helpers inspected return only the caller's own organization role/email, verify active membership/platform-admin status, or perform explicit organization-owner checks for invitation creation/revocation.
- `assign_financial_organization_id` is a trigger function, not a regular callable RPC. It derives tenant scope from parent rows, rejects cross-organization references, and requires an allowed organization role.
- `create_organization_invitation` requires authentication and organization-owner membership, limits invited roles to accountant/operator/viewer, and validates the email.
- `revoke_organization_invitation` locks and scopes the invitation, then checks organization-owner membership before revoking.

Security boundary still to verify:
- Database ACLs alone do not establish whether PostgREST exposes the `private` schema as an API schema. The database setting query did not expose the active PostgREST configuration. Verify the Supabase API exposed-schema setting/configuration explicitly before release. If `private` is exposed, review the callable private RPC surface and narrow it to intended wrappers; do not assume the schema name alone prevents RPC access.
- No grants or function definitions were changed. No financial data or Production resources were modified.


## RPC wrapper, search_path and RLS policy pass — 2026-12-01

Additional read-only Development checks:
- Enumerated public SECURITY INVOKER wrappers that delegate to `private` functions. The authenticated-executable wrappers are not themselves SECURITY DEFINER; the inventoried public wrappers were not executable by `anon`. The legacy 8-argument transaction overload and commercial stock movement wrapper were not executable by authenticated in the observed grants.
- Reviewed the private helper definitions for the wrapper families. The two helper functions without an obvious inline auth/tenant marker are utility/access-check helpers: `financial_record_organization_id` uses a strict table allowlist and reads only organization_id; `has_active_financial_access` explicitly requires active membership, active organization, and a valid subscription/trial/grace window. `post_journal_entry` first calls `require_financial_record_org` and additionally requires the organization owner role.
- All authenticated-executable private SECURITY DEFINER functions have a fixed search_path. 35 place `pg_catalog` first; 12 use `public, private, pg_temp`. Neither `anon` nor `authenticated` has CREATE privilege on either `public` or `private`, reducing search_path object-shadowing risk for those functions.
- Tenant-policy heuristic scan returned five intentionally exceptional policies rather than unscoped ordinary tenant access: billing events and subscription admin policies rely on `private.is_platform_owner()`; duplicate-charge alerts deny all client access. The platform-owner helper checks the authenticated user's row in `platform_admins` with role exactly `owner`; the broader admin helper accepts owner/support.
- This is a catalog/definition review, not a substitute for authenticated negative tests using two separate organizations. Those tests remain required before production release.

Outstanding API exposure question remains: the available project metadata and SQL catalog did not return the active PostgREST exposed-schema configuration. Do not infer that `private` is hidden solely because it is named private. Confirm the API exposed-schema allowlist in Supabase project API settings before release.


## Executed Dev tenant-isolation QA — 2026-12-01

Executed four existing manual QA scripts against `khaled-finance-commercial-dev` only. Each script was checked for its Dev-only header and explicit `BEGIN`/`ROLLBACK` boundary before execution; all synthetic fixtures were rolled back.

Results:
- `commercial_legacy_tenant_rls_manual.sql`: 23/23 PASS. Includes tenant A/B separation, outsider visibility, role-based visibility, hidden audit logs, direct browser write denial, cross-tenant project/account FK rejection, and tenant-scoped summary view visibility.
- `organization_context_manual.sql`: 4/4 PASS. Owner/accountant role follows selected organization; non-member and ambiguous multi-organization context are rejected.
- `financial_organization_propagation_manual.sql`: 3/3 PASS. Child financial rows inherit organization scope, explicit wrong organization is rejected, and non-members cannot create root records.
- `tenant_financial_rpc_authorization_manual.sql`: 6/6 PASS. Cross-tenant financial RPC rejected; idempotent overload is available; legacy non-idempotent overload denied; repeated request reuses the transaction and posts once; valid transfer journal is balanced.

Total executed tenant-isolation checks: 36/36 PASS. These results apply to the Development schema and synthetic rollback-only fixtures only. They do not certify Production, Paymob live settlement, browser end-to-end behavior, or PostgREST schema exposure.


## Executed control-plane and subscription QA — 2026-12-01

Executed six more existing rollback-only Development scripts. Each script was verified to target the isolated Development project and contain an explicit transaction rollback before execution.

- `commercial_control_plane_rls_manual.sql`: 20/20 PASS — owner/accountant/operator/viewer/outsider visibility, role-restricted organization changes, platform owner/support separation, verified-email onboarding, and 14-day trial creation.
- `commercial_invitations_manual.sql`: 10/10 PASS — owner invite/revoke, allowed invite roles, invitee email visibility and acceptance, rejection for unrelated users, and blocked direct membership writes.
- `subscription_access_expiry_manual.sql`: 8/8 PASS — active/trial access, expiry, cancellation, inactive organization, and seven-day past-due grace.
- `subscription_plan_features_manual.sql`: 5/5 PASS — Starter/Professional investment and real-estate feature gating.
- `subscription_member_limits_manual.sql`: 4/4 PASS — trial two-member and Professional three-member limits.
- `subscription_project_limits_manual.sql`: 4/4 PASS — Starter five-project and Professional thirty-project limits.

Additional checks in this pass: 51/51 PASS. Combined executed tenant, control-plane and subscription checks recorded in this report: 87/87 PASS. All fixture transactions rolled back. This is Development-only QA; it does not certify Production or real Paymob payment settlement.


- `platform_subscription_activation_manual.sql`: 3/3 PASS — platform owner can activate and audit a subscription; non-owner activation is rejected and creates no subscription.

Combined executed Development tenant, control-plane, subscription, and platform activation checks recorded in this report: 90/90 PASS. All were synthetic, rollback-only checks.


## Read-only Production integrity snapshot — 2026-12-01

Ran aggregate SELECT-only checks against the Production project. No writes, migrations, or account-level balance details were requested or changed.

Observed:
- 63 recorded migrations; 28 public base tables; all 28 have RLS enabled.
- Zero Production public tables currently have an `organization_id` column.
- 21 public SECURITY DEFINER functions.
- Zero unbalanced posted journal entries.
- Zero posted journal entries without lines.
- Zero active transactions without a posted journal entry.

The clean ledger-integrity counts are positive, but they do not make Production ready for the multi-tenant commercial release. The absence of tenant columns and legacy function authorization remains a hard blocker. Production schema/data must not be upgraded by replaying Development migrations wholesale.


## Supabase Advisor snapshot — 2026-12-01

- Development Security Advisor reports one warning: leaked-password protection disabled. No SECURITY DEFINER exposure warning was returned for the tenantized Development project.
- Production Security Advisor reports 14 authenticated-callable SECURITY DEFINER functions in the exposed `public` schema, plus the leaked-password-protection warning. These align with the legacy callable function inventory and are a release blocker until tenant-aware authorization is introduced and independently tested.
- Performance Advisor reports unused-index informational findings (96 Development, 30 Production at observation time). These are not treated as automatic drop candidates: low traffic, newly added indexes, and foreign-key/tenant integrity indexes can legitimately have zero observed scans. Do not remove them without workload evidence and query-plan review.


## Organization invitation delivery gap — 2026-12-01

Reviewed the actual UI and Development RPC definitions:
- The owner UI calls `create_organization_invitation` and then tells the invited person to register/sign in with the same email and accept the invitation from their own account.
- The database RPC creates or refreshes a seven-day invitation and enforces owner-only creation, allowed roles, email format, and duplicate-membership checks.
- There is currently no email-delivery call in the UI flow and no invitation-mail Edge Function in `supabase/functions`. Therefore an invitation is recorded, but the application does not itself send the invite email or a one-click acceptance link.

Release requirement before treating team onboarding as complete:
- Add a server-side invitation delivery path (for example, Supabase Auth invitation or a dedicated Edge Function backed by the configured transactional email provider).
- Keep provider/service-role credentials server-side; never put them in frontend environment variables.
- Ensure invite links return to the correct Preview/Production origin, and acceptance remains bound to the verified invited email and the existing one-use/expiry/revocation checks.
- Add rollback-only tests for delivery failure/retry and ensure a failed email send does not silently mark an invitation as delivered.

No email was sent and no database or deployment settings were changed during this review.


## Organization invitation email implementation — 2026-12-01

Implemented on the commercial-v2 branch and deployed to the isolated Development Supabase project:
- Added `supabase/functions/send-organization-invitation/index.ts` as a JWT-protected Edge Function.
- Active Development function: `send-organization-invitation`, version 2, `verify_jwt=true`.
- The function verifies the caller's Supabase session, checks the invitation is still pending and unexpired, and independently confirms the caller is an active organization owner before sending.
- It uses a strict application-origin allowlist (production Pages host, Pages preview subdomains, and localhost), escapes organization/role content for HTML, and sends Arabic HTML + text email through Resend.
- The frontend now invokes the delivery function after creating/upserting the invitation and distinguishes "invitation saved but email not sent" from confirmed delivery.
- Resend credentials are read only from Edge Function secrets: `RESEND_API_KEY` and `INVITATION_FROM_EMAIL`. They are not frontend variables and were not supplied or exposed in this implementation session.
- Until those two secrets are configured in Development, the function intentionally returns a configuration error and no email is sent. Re-submitting the same invitation refreshes its seven-day validity and retries delivery.

Validation:
- Development Edge Function deployment succeeded (version 2, JWT verification enabled).
- The UI and function source are committed to `commercial-v2`.
- CI is running for the latest implementation commits; no browser end-to-end email delivery was attempted.
- No invitation email was sent and no real recipient was contacted.
- This implementation has not been deployed to Production or to the Pages Preview site yet.
