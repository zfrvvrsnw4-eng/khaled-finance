# Mizan Doc — Release Readiness Checkpoint
Date: 2026-12-01
Branch: commercial-v2
Production project: vfjplrmaduoxhgpcwtsr
Development project: buvaukrdvsxvfynwyoku

## User-confirmed functional testing
The product owner reports that all manual tests are successful, including the owner, accountant, and operator roles. These are accepted as completed user-run functional tests; this checkpoint does not claim that the assistant independently repeated authenticated end-to-end tests.

## Live database comparison (read-only)
### Development
- 50 public base tables.
- 45 of 50 have an organization_id column.
- The five intentionally global tables without organization_id are: organizations, platform_admins, platform_audit_logs, subscription_plans, user_profiles.
- RLS is enabled on all 50 public base tables.
- No SECURITY DEFINER function in public is executable by authenticated users (catalog check).
- Thirteen of the fourteen sensitive financial RPC implementations were found in private schema and all thirteen call require_financial_record_org, require_current_organization, or has_financial_role. current_user_role is a tenant-aware helper in private.
- Supabase performance issue scan returned no warnings.

### Production
- 28 public base tables.
- All 28 have RLS enabled.
- None of the 28 has an organization_id column.
- 14 SECURITY DEFINER functions in public are executable by authenticated users and use the legacy global public.current_user_role() helper; none of their definitions references organization_id/org_id.
- Supabase performance issue scan returned no warnings.
- Leaked Password Protection is disabled (Auth warning).

## Trigger review refinement
The following Production trigger functions are SECURITY DEFINER:
- allocate_unit_receipt_to_installments()
- convert_active_reservations_on_unit_sale()
- protect_user_profile_role()

Their Development counterparts also exist. The receipt allocator and reservation-to-sale conversion contain no direct organization guard in their function bodies. Their safety therefore depends on surrounding RLS, tenant-assignment triggers, and related foreign-key checks. This must be verified with explicit two-organization negative tests and cross-tenant UUID substitution tests; do not treat their presence in Development as proof of full hardening.
The user_profiles table in Development has only a self-read SELECT policy; its legacy role-protection trigger should be reviewed against the organization_members authorization model before porting or retiring.

## Deployment verification
Cloudflare Pages Preview deployment for commit 16ddc9403e4da2161c63a386b1070a58eb78f736 completed all stages successfully:
https://93cb40b9.khaled-finance.pages.dev
The Preview deployment uses the Development Supabase project (buvaukrdvsxvfynwyoku), not Production. It is not a Production release.
The GitHub combined status also reported two Vercel checks as failures pointing to a Vercel team-invite URL; these are not the Cloudflare Pages build/deploy stages. Investigate only if Vercel is intended to be part of the release pipeline.

## Schema and migration drift
Development has a substantially newer schema/migration history than Production. Production migration history currently ends at 20261123125500 (create_unit_customer_statement_views), while Development contains many later migrations through 20261201153211, including tenant scoping, role/RPC hardening, real-estate lifecycle, subscription, and payment ledger work.
Do not run db push, merge a Supabase branch, or replay Development migrations wholesale into Production. Production needs a deliberately designed, ordered, additive migration plan with explicit backfills and rollback/restore steps.

## Release blockers and gates
1. Create or obtain a genuine isolated copy/restore of Production data. A Supabase development branch does not carry Production data.
2. Reconcile schema drift table-by-table and column-by-column; preserve existing owner/operator accounts, historical accounting records, and all real-estate records.
3. Add organization and membership model, backfill organization_id on all tenant-owned financial and real-estate records, and enforce composite tenant-consistent foreign keys.
4. Port organization-aware role resolution and the tested private financial RPC implementations only after signature/schema reconciliation. Keep public RPC signatures stable for the app.
5. Harden and negative-test the three SECURITY DEFINER trigger paths and all other privileged triggers.
6. Test two organizations with deliberate cross-tenant UUID substitution across SELECT, INSERT, UPDATE, DELETE, RPCs, reports, units, reservations, sales, receipts, refunds, installments, settlements, and audit records.
7. Re-run accounting invariants and owner/accountant/operator functional tests on the isolated copy.
8. Enable leaked-password protection after checking signup/reset flows.
9. Re-run Supabase security/performance/health checks and backup/restore rehearsal.
10. Obtain explicit approval before any Production schema/data migration, domain connection, Paymob activation, or release promotion.

## Product scope
Keep Mizan Doc focused on financial/accounting management for projects, investments, and real estate. Preserve units, reservations, contracts/sales, receipts, installments, refunds, project costs, and financial reports. General trade inventory/procurement/stock remains retired.
