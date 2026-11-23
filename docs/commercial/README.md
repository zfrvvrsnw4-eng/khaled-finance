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
- The complete legacy financial schema has been reconstructed in development from schema metadata only: 28 financial tables, 66 original foreign keys, 59 additional indexes, 46 public function definitions, 20 triggers, and five reporting views. No production row data was copied.
- Added nullable `organization_id` to 27 tenant-owned financial tables (global `user_profiles` is intentionally not tenant-owned), organization indexes, and 59 composite foreign keys. A database trigger derives child scope from parent records and rejects mismatched or unauthorized tenant references. Columns remain nullable until a rehearsed backfill is completed.
- Active organization context is sent as `x-organization-id` and validated against active database membership. Read policies are scoped to that organization; write policies distinguish owner/accountant/operator from viewer. Audit-log visibility is restricted to owner/accountant.
- Customer-facing financial RPC implementations that require SECURITY DEFINER are stored in the non-exposed `private` schema behind SECURITY INVOKER wrappers in `public`. Internal reversal helpers are not callable by clients. The latest development Supabase security advisor scan returned zero findings.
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
- The 27 tenant-owned legacy tables now have nullable `organization_id`, unique `(organization_id,id)` keys, and 59 composite foreign keys for same-organization references.
- Parent-derived organization propagation is implemented for projects, people, accounts, transactions, journals, settlements, project costs, and real-estate records. Cross-tenant relationship tests reject mismatched project/person/account/transaction/journal references.
- RLS read policies are scoped to the selected organization. Supported master-data write policies and scoped financial RPCs are enabled in development; ledger tables remain protected from direct client writes.
- Do not make `organization_id` NOT NULL or import any production rows until the legacy organization, owner identity, backup/restore path, complete relationship backfill, and accounting reconciliation are rehearsed and approved.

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
- Add repeatable build, lint, typecheck, and test commands; preserve lockfile.

### Gate 1 — Tenant model and migration rehearsal
- Build organizations and membership model in isolated database.
- Add organization scope to every tenant-owned table.
- Backfill current records to a single legacy organization in a rehearsal copy.
- Replace global role policies with organization-scoped RLS and explicit platform-admin policies.
- Test cross-tenant SELECT/INSERT/UPDATE/DELETE and RPC abuse cases.
- Reconcile record counts, foreign-key integrity, trial balance, cash balances, investor balances, settlement totals, and closure payables.
- No production rollout until every test passes and backup/rollback is proven.

### Gate 2 — SaaS control plane
- Owner-only admin console for organizations, plans, subscriptions, trial status, suspensions, and audit trail.
- Server-enforced plan entitlements and usage limits.
- Customer onboarding and organization creation.
- Email verification, password reset, MFA policy, and abuse/rate-limit controls.

### Gate 3 — Customer product
- Organization switcher (only when a user belongs to multiple organizations).
- Organization settings, member invitations, role management, and export.
- Feature gating with clear read-only states.
- Arabic-first responsive UX; English support; EGP defaults and explicit currency handling.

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
1. Complete the production schema/application inventory and reconcile it with the existing financial workflows (schema-only table/function/view/index baseline is now present in dev; grants and legacy RLS policy inventory remain to verify).
2. Finish organization_id propagation through every financial RPC, trigger, audit record, and frontend write path; 27 tenant-owned tables now have nullable organization scope columns.
3. Implement tenant-scoped RLS policies and verify role-specific SELECT/INSERT/UPDATE/DELETE plus cross-tenant RPC abuse cases. Composite FK checks are in place and a cross-tenant agreement insertion was rejected.
4. Build a repeatable financial-data backfill and reconciliation rehearsal before connecting the legacy app to the commercial tenant model.
5. Finish the invitation email delivery workflow (the current portal creates pending invitations; the owner must notify the invitee separately until a verified email provider is connected).
6. Bootstrap the platform Owner allowlist only after the intended owner signs up and verifies email in the dev project; use the guarded example `supabase/ops/bootstrap_platform_owner.sql.example` with the confirmed email. Do not infer or create a guessed email.
7. Finish the platform admin console, billing lifecycle, exports, and desktop/offline sync before any commercial release.
