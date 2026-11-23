# Khaled Finance Commercial v2

## Product decisions
- Initial market: Egypt; architecture must allow later regional expansion.
- Product name: Khaled Finance.
- Customer segments: investors/project operators and ordinary small/medium businesses.
- Delivery: hosted SaaS plus an independently installable local desktop edition.
- Trial: 14 calendar days, calculated and enforced server-side.
- Platform administration: the platform Owner account only. Customer organizations have their own internal roles and administrators.

## Current baseline (verified 2026-11-23)
- Repository: zfrvvrsnw4-eng/khaled-finance; production branch: main.
- Frontend: React 18, TypeScript, Vite 6.
- Backend: Supabase Auth and PostgreSQL.
- Current client reads VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY and uses the public anon/publishable client only.
- Existing app includes projects, people, investment agreements, settlements, accounts, transactions, journal, reports, and real-estate workflows.
- Existing production schema has RLS enabled on all 28 public tables, but current policies authorize by a global owner/operator profile role and do not provide organization-level tenant isolation. A generated schema-only TypeScript snapshot is preserved at `docs/commercial/production-schema.types.ts` for migration design; it contains no production row data.
- Existing business tables do not yet consistently carry organization_id/tenant_id. The legacy accounting app is therefore still not tenant-safe and is not exposed through the new SaaS onboarding route.
- Production currently contains live financial records. No commercial schema changes or test writes are authorized on production.
- Isolated Supabase development project created and verified ACTIVE_HEALTHY: `khaled-finance-commercial-dev` (`buvaukrdvsxvfynwyoku`, eu-central-1), created at $0/month.
- The commercial control-plane, security-hardening, verified-email onboarding, secure invitation, legacy schema, tenant-scope, composite-FK, and read-only tenant RLS migrations are applied only to that development project. Eight control-plane tables exist with RLS enabled; the 14-day trial plan is seeded. The organization-creation RPC requires an authenticated user with a non-null `auth.users.email_confirmed_at`. Before public launch, also enable Supabase Auth email confirmations and leaked-password protection in the project Auth settings; these dashboard-level settings are not changed by the database migration.
- The public helper functions were moved into the non-exposed `private` schema. All SECURITY DEFINER business logic for onboarding and invitations is kept in the non-exposed `private` schema behind narrowly granted SECURITY INVOKER RPC wrappers in `public`. The latest development security advisor scan has no high-severity findings; it reports 28 informational `RLS enabled, no policy` notices on the legacy financial tables. These tables intentionally remain default-deny until tenant-aware policies and RPC enforcement are ready.
- An Arabic-first responsive SaaS signup/login and organization-onboarding portal is the default entry point on this branch. The legacy financial application source remains preserved in `src/App.tsx` but is intentionally not wired into this commercial preview until its data layer is tenant-scoped; do not merge the branch into production before that integration. A read-only platform-owner overview displays organizations and subscription status after the allowlisted Owner signs in. It defaults to the isolated development Supabase URL and public anon key when no environment variables are supplied. If an environment override points anywhere other than `buvaukrdvsxvfynwyoku`, the client is not created at all, so no production reads or writes can occur from this preview.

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

## Proposed data model (design only; not applied)
- organizations, organization_members, platform_admins, subscription_plans, subscriptions, billing_events, organization_settings, and platform_audit_logs are now created on the isolated development database. See `supabase/migrations/20261123145243_commercial_control_plane.sql` and `supabase/migrations/20261123145354_commercial_security_hardening.sql`.

All legacy tenant-owned business tables still require a staged organization_id migration and verified backfill. Foreign keys between tenant-owned records should include organization_id where practical, e.g. (organization_id, project_id) references projects(organization_id,id). Existing globally unique IDs do not alone prove tenant ownership.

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
