# Mizan Doc — Production Cutover Migration Blueprint
Date: 2026-12-01
Branch: commercial-v2
Status: DESIGN ONLY — NOT EXECUTED

## Confirmed product and organization naming
Per the owner's instruction, use the same name for both organization fields:
- `organizations.legal_name`: `Mizan Doc`
- `organizations.display_name`: `Mizan Doc`
- Brand lockup remains `Mizan Doc` with `ACCOUNTING MADE EASY` underneath and the already-approved icon.

This records the requested application values. It does not assert that this wording is a registered legal-entity name under Egyptian law; registration details must match the actual legal documents if/when those are required.

## Environment and safety boundary
- Repository: `zfrvvrsnw4-eng/khaled-finance`
- Target branch: `commercial-v2`
- Development Supabase project: `buvaukrdvsxvfynwyoku`
- Production Supabase project: `vfjplrmaduoxhgpcwtsr`
- Production is not to be modified by this blueprint.
- No migration, DDL, DML, data backfill, deploy, merge to main, or production setting change was performed while preparing this document.

## Confirmed schema delta
Latest catalog comparison recorded in `docs/PRODUCTION_CUTOVER_ASSESSMENT_2026-12-01.md`:
- Development has 50 public base tables; Production has 28.
- Development has 45 tenant-scoped base tables with `organization_id`.
- Of those 45, 27 tables already exist in Production and need a carefully staged tenant-column rollout.
- 18 tenant-scoped tables are new relative to Production.
- Development has 6 views; Production has 5. `commercial_stock_balances` is a view, not a base table.
- Development and Production migration histories have zero overlapping versions. Do not replay either environment's full migration history into the other.
- Production currently has no public base table with `organization_id`.

## Migration package design — forward-only, Production-specific
These are proposed files/phases, not executable SQL yet. Each phase must be derived from Production's live catalog and tested on a restorable clone before approval.

### Phase 0 — immutable preflight and recovery proof
1. Take a provider-supported Production backup/export.
2. Restore it into an isolated Supabase project.
3. Run `supabase/release/production_preflight_readonly.sql` on the restored clone.
4. Save baseline counts, account balances, journal integrity, legacy field values, policies, grants, foreign keys, and function signatures.
5. Demonstrate that the clone can be restored again from the backup. A backup that has not been restore-tested is not a release gate pass.

### Phase 1 — control plane
Adapt, do not blindly replay, the relevant definitions from:
- `20261123145243_commercial_control_plane.sql`

Create the required control-plane objects in dependency order: organizations, organization membership, platform administration, plans, subscriptions, billing events, organization settings, audit records, indexes, policies, and tightly scoped helper/RPC functions.

Seed/ensure the trial plan idempotently. Preserve the current rule that a trial is created by the trusted organization-creation RPC, with a database-enforced fixed 14-day duration. Never seed a paid subscription or represent a failed/pending payment as paid.

### Phase 2 — additive tenant columns on the 27 existing tables
Derive the exact target table list from the Development catalog and Production live catalog at release time. Add nullable `organization_id` columns first, with indexes and organization foreign keys. Do not make columns NOT NULL until every row has a verified owner organization and all checks pass.

Do not rely on `CREATE TABLE IF NOT EXISTS` or `ADD COLUMN IF NOT EXISTS` alone as a safety mechanism: compare types, constraints, defaults, indexes, and existing objects, and stop on any unexpected shape.

### Phase 3 — tenant backfill and integrity constraints
Backfill must use an explicit, reviewed mapping from each legacy record to an organization. Never assign all existing Production data to Mizan Doc merely because it is the first organization created.

Before setting NOT NULL:
- prove zero unscoped rows in every tenant table;
- prove each child row and every referenced parent have the same organization;
- preserve all primary keys and all existing financial values;
- check for orphaned records and duplicate/ambiguous relationships;
- snapshot and compare all legacy share/loss values and balances.

Add composite tenant foreign keys only after the referenced unique indexes and parent/child backfill are proven. Use the actual Production foreign-key inventory; do not assume the Development baseline exactly matches Production.

### Phase 4 — 18 new tenant-scoped tables and dependent objects
Create only the new tables absent from Production, after confirming their complete column definitions and dependencies from the current Development schema. Build in dependency order (parent/master records before child/receipt/allocation records). Add their indexes, unique constraints, foreign keys, and comments only after the dependency graph is validated.

### Phase 5 — RLS, views, triggers, and RPC hardening
Adapt the policies and function bodies from the tenant-scope, read-access, write-RPC, and subscription-access migrations:
- `20261123153227_enable_legacy_tenant_read_rls.sql`
- `20261123153509_propagate_financial_organization_scope.sql`
- `20261123153511_enable_tenant_scoped_read_only_access.sql`
- `20261123154851_secure_remaining_tenant_write_rpcs.sql`
- `20261123160953_enforce_subscription_access_on_financial_data.sql`

Do not bulk-rewrite Production functions by text substitution. Compare each function signature, body, SECURITY DEFINER setting, search_path, owner, and grants. Review every table's policies and every view's `security_invoker` setting. Test member isolation, cross-tenant references, role boundaries, subscription expiry/grace behavior, idempotency, and webhook replay protections.

### Phase 6 — compatibility and workflow changes
Review and adapt separately:
- `20261124151625_rename_parent_share_to_developer.sql`
- `20261124145806_protect_project_owner_capital_basis_fields.sql`
- `20261125184139_add_project_type_for_workflow.sql`

For legacy financial renames, preserve numeric values exactly and maintain read/payment compatibility for historical `party_type='owner'` allocations while new developer entitlements use the new terminology. Do not drop legacy compatibility until all dependent functions, views, reports, and historical rows are reconciled.

### Phase 7 — postflight and release decision
Run the read-only preflight again and compare with the saved baseline:
- all original Production row counts and primary keys preserved;
- all account balances unchanged by schema-only work;
- zero unbalanced posted journal entries;
- zero active transactions without a posted journal entry;
- zero posted journal entries without lines;
- zero tenant rows without organization scope;
- zero cross-organization references;
- RLS and view security verified;
- SECURITY DEFINER exposure reviewed and grants least-privilege;
- all customer workflows and subscription gates pass on the restored clone.

Only after a successful rehearsal, recovery proof, and an explicit owner approval should a separately reviewed Production release plan be considered.

## Current release blockers
1. No successful restore rehearsal has been evidenced.
2. Production's historical financial records have not yet been explicitly classified as belonging to the new Mizan Doc tenant or to a separate legacy tenant. This decision controls the backfill and must not be guessed.
3. The Production schema is structurally older than Development; the exact Production-specific SQL must be generated from live metadata and validated on a restored clone.
4. The Supabase Auth leaked-password protection warning remains open from the previous security review.
5. Paymob end-to-end Sandbox payment has not been proven; payment activation remains deferred as previously agreed.

## Source migrations reviewed for this design
- `20261123145243_commercial_control_plane.sql`
- `20261123151857_legacy_financial_table_baseline.sql`
- `20261123152140_lock_legacy_schema_baseline.sql`
- `20261123152413_add_tenant_scope_to_legacy_financial_tables.sql`
- `20261123152453_add_tenant_composite_foreign_keys.sql`
- `20261123153227_enable_legacy_tenant_read_rls.sql`
- `20261123153509_propagate_financial_organization_scope.sql`
- `20261123153511_enable_tenant_scoped_read_only_access.sql`
- `20261123154851_secure_remaining_tenant_write_rpcs.sql`
- `20261123160953_enforce_subscription_access_on_financial_data.sql`
- `20261124151625_rename_parent_share_to_developer.sql`
- `20261124145806_protect_project_owner_capital_basis_fields.sql`
- `20261125184139_add_project_type_for_workflow.sql`

## Execution log
Design document only. No database changes or deployment were made.
