# Production baseline audit — 2026-11-23

This is a read-only inventory of the currently connected production Supabase project. It is not a penetration test and does not authorize production changes.

## Inventory
- Public base tables: 28.
- Public views: 5.
- Public-schema functions: 46.
- Public-schema triggers: 37.
- RLS enabled: 28/28 public base tables.
- Tables without RLS: 0.
- The public business schema includes accounting, investors/people, projects, agreements, settlements, closure payments, real-estate units/sales/installments, audit logs, and user profiles.
- Existing migrations through 2026-11-23 include extensive financial integrity protections: atomic transaction posting, idempotency, settlement approvals, payout reversals, project closure reconciliation, EGP-only controls, and real-estate workflows.

## Commercial blockers
1. Existing policies generally authorize users by a global `current_user_role()` value of `owner` or `operator`. This is not tenant isolation.
2. Existing business tables do not consistently carry `organization_id`; current model is effectively one shared organization.
3. There are 14 Supabase security-advisor findings for SECURITY DEFINER functions executable by authenticated users. These are not automatically exploitable; each function needs body-level authorization review before changing grants or execution mode. Do not blanket-revoke or blanket-convert them because core financial workflows may depend on controlled privileged execution.
4. Supabase Auth leaked-password protection is disabled.
5. Production contains live financial data and cannot be used as the commercial migration test bed.
6. The separate isolated development project has now been created and verified healthy (`buvaukrdvsxvfynwyoku`, eu-central-1). Tenant schema, RLS, scoped RPCs, and regression tests were implemented there only.

## Security-advisor details
The 14 flagged functions include privileged settlement approval/preparation, transaction posting/edit/cancellation, investor payout and reversal, project closure and owner payout, account opening-balance creation, and real-estate reservation deposit/refund operations. Each must be reviewed for:
- explicit authenticated-user check;
- organization membership check (to be added);
- object ownership check for every referenced ID;
- fixed search_path;
- least-privilege EXECUTE grants;
- safe handling of idempotency keys;
- atomic writes and immutable audit trail.

The Auth advisor also reports leaked-password protection disabled. Enable after reviewing the current Auth configuration and testing sign-in/password-reset flows.

## Safe implementation rule
No `organization_id` columns, RLS rewrites, function replacements, trial records, billing records, or test transactions have been written to production. The isolated development project now contains the schema-only baseline and tenant-scoped layer; 95 rollback-only checks pass there and its security advisor reports zero findings. This does not change the production release gate: any tenant migration must still be rehearsed against a verified backup, full row backfill, and accounting reconciliation before production rollout.


## Superseding verification note — 2026-12-01

The historical snapshot above is retained for audit history. The current release-readiness report supersedes its Development QA counts and tenant-schema inventory:
- Current Development tenant schema: 45 organization-scoped public base tables with non-null `organization_id`, plus tenant composite foreign-key constraints.
- Current executed rollback-only tenant/control-plane/subscription QA recorded in `docs/PRODUCTION_RELEASE_READINESS.md`: 90/90 PASS.
- Current Supabase Advisor: Development has the leaked-password-protection warning only; Production still has 14 authenticated-callable public SECURITY DEFINER warnings and the leaked-password warning.
- Production remains unchanged and is not approved for commercial multi-tenant release. See `docs/PRODUCTION_RELEASE_READINESS.md` for the current blockers and evidence.
