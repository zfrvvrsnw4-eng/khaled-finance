# Khaled Finance Commercial v2

## Product decisions
- Initial market: Egypt; architecture must allow later regional expansion.
- Product name: Khaled Finance.
- Customer segments: investors/project operators and ordinary small/medium businesses.
- Delivery: hosted SaaS plus an independently installable local desktop edition.
- Trial: 14 calendar days, calculated and enforced server-side.
- Platform administration: the platform Owner account only. Customer organizations have their own internal roles and administrators.

## Current baseline (verified 2026-11-23)
- Repository: `zfrvvrsnw4-eng/khaled-finance`; production branch: `main`; commercial work remains isolated on `commercial-v2`.
- Frontend: React 18, TypeScript, Vite 6. Backend: Supabase Auth and PostgreSQL.
- Production project `Khaled Finance` (`vfjplrmaduoxhgpcwtsr`) remains unchanged. No production schema writes, production test rows, or customer-data exports were performed.
- Isolated development project: `khaled-finance-commercial-dev` (`buvaukrdvsxvfynwyoku`, eu-central-1), status verified healthy.
- Commercial control plane contains nine RLS-protected tables: organizations, memberships, platform admins, plans, subscriptions, billing events, organization settings, platform audit logs, and organization invitations. Trial is 14 days and invitation expiry is seven days. Email delivery for invitations is still manual until a provider is configured.
- The complete legacy financial schema has been reconstructed in development from schema metadata only: 28 financial tables, five reporting views, 20 original business triggers, 46 legacy financial function implementations, and the existing index/constraint definitions. No production row data was copied.
- All 27 tenant-owned financial tables have nullable `organization_id` columns, tenant-aware composite foreign keys, and parent-derived organization-scope validation. New writes require a verified organization; nullability remains only for the future legacy backfill. `user_profiles` remains a global identity table with self-read-only access. The development schema has no legacy customer rows, so no production backfill has been performed.
- Active organization context is sent as `x-organization-id` and validated against active database membership. Tenant SELECT policies cover all 27 financial tables; audit-log visibility is restricted to owner/accountant. Scoped master-data writes are enabled only through role-specific RLS policies and grants. Ledger, journal, cost, receipt, and settlement mutations remain behind guarded RPCs or narrowly scoped draft creation.
- The 18 customer-facing financial RPC implementations are stored in the non-exposed `private` schema behind SECURITY INVOKER wrappers in `public`; the internal journal reversal helper and legacy settlement-preparation RPC are not callable by clients. The latest development Supabase security advisor scan returned zero findings. The performance advisor reports unused indexes because the isolated development database is empty; do not remove them before workload testing.
- Ten manual regression suites have been run on development: 96 checks passed, covering control-plane roles, invitations, organization context, tenant RLS, composite foreign keys, financial RPC authorization, and scoped writes. All fixtures were rolled back; a follow-up query confirmed zero QA users, QA organizations, or financial fixture rows remain.
- The Arabic-first portal now opens the existing financial application inside the selected organization workspace and passes the organization role. The app uses the same guarded development client and selected-organization request context; no service-role key is present in the browser.
- The financial data plane in development is still an empty schema rehearsal, not a migrated copy of the production ledger. Full financial-data backfill, balance reconciliation, end-to-end workflow coverage, production backup verification, and deployment verification remain release gates.
- Enable Supabase Auth email confirmations and leaked-password protection in project Auth settings before public launch; those dashboard-level settings are not changed by the database migrations.
- The independently installable desktop/offline edition and live billing remain later milestones; neither is ready for customer release.

## Non-negotiable safety rules
1. Never weaken or bypass existing financial invariants to add SaaS features.
2. Never expose Supabase service-role or secret keys in browser/desktop client bundles.
3. Every customer-owned row must be scoped to an organization on the server/database, not only filtered in the UI.
4. Use composite foreign keys or equivalent database constraints to prevent cross-organization references.
5. Every exposed table must have RLS. Every policy must include organization membership/authorization checks.
6. Never trust user-editable user_metadata for authorization. Use database membership records and server-verified identity.
7. Financial operations remain atomic, idempotent, auditable, and double-entry balanced.
8. No destructive production migration, live data migration, paid resource creation, or billing activation without explicit approval.
9. The existing production data becomes the first organization only through a rehearsed, reversible migration with verified backup and balance reconciliation.
10. Local offline mode must not silently overwrite financial history. Conflicts require explicit resolution or compensating entries.

## Target architecture
- Shared domain/application layer: accounting rules, validation, allocation, and permission contracts.
- Cloud adapter: Supabase Auth, PostgreSQL, RLS, and server-side/Edge Function operations.
- Local adapter: Tauri desktop shell with SQLite database and encrypted local secrets.
- Sync layer: durable outbox with UUID operation IDs, idempotency keys, server acknowledgements, cursor-based pull, conflict detection, and explicit handling of immutable financial entries.
- Web/PWA remains online-first. The desktop local edition is a later milestone and must be separately packaged and tested.
- Platform control plane: platform_admins, organizations, plans, subscriptions, billing events, usage entitlements, and platform audit log.
- Tenant data plane: organization memberships, projects, people, agreements, accounts, transactions, journals, settlements, real-estate records, and tenant-scoped audit records.

## Tenant data model and migration state
- The control-plane schema is applied only to the isolated development project. The exact migration history is preserved under `supabase/migrations/`.
- The 27 tenant-owned legacy tables now have nullable `organization_id`, unique `(organization_id,id)` keys, and 59 composite foreign keys for same-organization references. Database triggers enforce non-null scope for new writes; existing nullability is reserved for the later legacy backfill. The development schema contains no production rows; this is a schema rehearsal, not a production data migration.
- Parent-derived organization propagation and cross-tenant validation are implemented for projects, people, accounts, transactions, journals, settlements, project costs, and real-estate records. Regression tests reject mismatched project/person/account/transaction/journal references.
- RLS read policies are scoped to the selected organization. Supported master-data write policies and scoped financial RPCs are enabled in development; ledger tables remain protected from direct client writes. The private implementations are reached only through public invoker wrappers.
- Production remains unchanged. Before any production data migration, rehearse the legacy organization assignment, owner identity, verified backup/restore path, full relationship backfill, trial-balance reconciliation, investor balances, settlement totals, and closure payables.

## Authorization model
- Platform Owner: access to control-plane administration only; customer financial data is not automatically visible. Any exceptional support access must be time-bound, reason-coded, approved, and audited.
- Organization Owner: manages that organization's users and settings.
- Accountant: accounting operations and reports as explicitly granted.
- Operator: permitted day-to-day data entry, without privileged administration.
- Viewer: read-only access.
- Authorization is enforced in database RLS and trusted server-side functions. Client route guards are UX only.

## Subscription lifecycle
- trialing: 14 days from server-recorded trial_started_at.
- active: paid/current entitlement.
- past_due: payment issue; apply a documented grace period.
- suspended: financial write operations disabled; export/read-only access follows published policy.
- cancelled: cancellation scheduled or effective according to paid-through date.
- expired: trial/paid term ended.
- Webhook processing must verify provider signatures and be idempotent.
- Do not ship live billing until provider onboarding, Egyptian legal/tax review, invoice treatment, refund rules, and webhook tests are complete.

## Delivery sequence and acceptance gates
### Gate 0 — Baseline and safe development
- Create isolated Git branch (done: commercial-v2).
- Inventory all tables, columns, foreign keys, policies, views, triggers, RPCs, grants, auth flows, environment variables, and deployment workflows.
- Obtain an isolated database for development (done: `khaled-finance-commercial-dev`, $0/month).
- Repeatable TypeScript/production build and migration-safety checks now run in GitHub Actions. The latest verified code commit passed both workflows and deployed successfully to the Cloudflare Pages branch preview. Browser end-to-end coverage, broader financial regression automation, and a separate Cloudflare Worker build issue remain open; green CI is not a full release gate.

### Gate 1 — Tenant model and migration rehearsal
- Build organizations and membership model in isolated database. (Development implementation and regression tests complete.)
- Add organization scope, parent-derived propagation, composite foreign keys, and selected-organization RLS to tenant-owned tables. (Development implementation complete; columns remain nullable pending backfill.)
- Backfill current records to a single legacy organization in a rehearsal copy. (Not started; no production rows have been copied.)
- Complete exhaustive cross-tenant SELECT/INSERT/UPDATE/DELETE and every-RPC abuse tests. (Core tests pass; full workflow matrix remains open.)
- Reconcile record counts, foreign-key integrity, trial balance, cash balances, investor balances, settlement totals, and closure payables. (Not started; requires a data-bearing rehearsal copy.)
- No production rollout until every test passes and backup/rollback is proven.

### Gate 2 — SaaS control plane
- Owner-only admin console for organizations, plans, subscriptions, trial status, suspensions, and audit trail.
- Server-enforced plan entitlements and usage limits.
- Customer onboarding and organization creation.
- Email verification, password reset, MFA policy, and abuse/rate-limit controls.

### Gate 3 — Customer product
- Organization selection and opening the financial workspace are implemented in the portal.
- Member invitations, invitation acceptance, and revocation are implemented; email delivery is still manual until a provider is configured.
- Organization settings, full role-management UX, exports, and feature-entitlement UI remain to be completed.
- Arabic-first responsive UX is implemented; English support and broader currency handling remain to be completed.

### Gate 4 — Local desktop edition
- Tauri packaging and SQLite migrations.
- At-rest encryption and OS credential storage.
- Offline operation queue and sync protocol.
- Conflict policy, device registration/revocation, backup/restore, and update signing.
- Security review before distributing installers.

### Gate 5 — Commercial readiness
- Payment provider integration and webhook verification.
- Legal pages, privacy policy, terms, data retention/deletion, Egyptian tax/e-invoice review as applicable.
- Monitoring, error reporting, backups, restore drills, incident response, customer support, and release process.
- Pilot with 5–10 consenting organizations before public launch.

## Immediate next tasks
1. Complete end-to-end tests for every financial workflow in the actual React workspace, including transaction reversals, settlements, project closure, investor payments, and real-estate receipts/installments.
2. Rehearse a full production-to-development data backfill with record counts, composite-FK validation, trial-balance reconciliation, investor balances, settlement totals, and closure payables. No production rows have been copied.
3. Repair the GitHub Actions runner-startup failure and add repeatable typecheck/build/test gates; the latest Actions runs have no jobs or code-level logs.
4. Finish invitation email delivery (the portal creates pending invitations; the owner must notify invitees separately until a verified provider is connected).
5. Bootstrap the platform Owner allowlist only after the intended owner signs up and verifies email in development; use `supabase/ops/bootstrap_platform_owner.sql.example` with the confirmed email. Do not infer or create a guessed email.
6. Complete the platform admin actions, billing lifecycle, exports, Auth hardening, and desktop/offline sync before any commercial release.
