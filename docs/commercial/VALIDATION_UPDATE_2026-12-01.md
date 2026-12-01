# Mizan Doc — validation update (2026-12-01)

Branch: `commercial-v2`  
Development Supabase project: `buvaukrdvsxvfynwyoku`  
Production Supabase project: `vfjplrmaduoxhgpcwtsr`

## Verified on this pass

- GitHub Actions for commit `408be37fc0eb698c8ccc0e88cc5bae3b390495d1`: **Build Khaled Finance succeeded** and **Commercial v2 checks succeeded**.
- Cloudflare Pages Preview for that exact commit completed build/deploy successfully: https://ce3cca47.khaled-finance.pages.dev.
- Development Edge Functions are active: `create-paymob-checkout` v10 (`verify_jwt=true`) and `paymob-webhook` v6 (`verify_jwt=false`; validates HMAC in function code).
- Development payment data inventory: 0 payment orders, 0 pending orders, 0 succeeded orders, and 0 billing events at the time of review. This is an inventory only, not a Paymob Sandbox end-to-end test.
- Development Supabase warning findings: leaked-password protection disabled; `public.admin_activate_subscription` is SECURITY DEFINER and executable by authenticated users. The function has an internal Platform Owner authorization guard; retain the warning as an explicit privileged-RPC review item until the API exposure/authorization design is signed off.
- The current CI suite reports success. The Development manual SQL regression suites currently record **131 explicit PASS assertions** for tenant isolation, invitations, role/seat limits, subscription expiry/grace, plan feature enforcement, and project caps. These are database-level tests, not browser E2E or Production certification.

## User-accepted functional workflows

On 2026-12-01, the user explicitly confirmed that the following application workflows have already been tested by them and passed:
- Financial operations
- Settlements
- Project closure
- Archiving

This is recorded as user acceptance evidence; it is not represented as an independent automated retest in this validation note.

## Remaining release blockers

1. Paymob Sandbox credentials/configuration and a real Sandbox payment lifecycle have not been verified. Do not switch `PAYMOB_MODE` to live.
2. Production migration history and schema drift remain unresolved. Do not replay Development migrations or deploy the commercial app to Production.
3. Production-preserving migration rehearsal, backup/restore rehearsal, financial reconciliation, and rollback rehearsal remain mandatory.
4. Auth hardening, transactional email delivery, Platform Owner recovery/provisioning, and legal/privacy/operational readiness remain outstanding.
5. Do not merge PR #1, run Production migrations, or deploy Production without explicit owner approval.

## Safety boundary

All work in this update is read-only except this documentation commit on `commercial-v2`. No Production resources, Production financial data, or live payment settings were changed.

## Additional invitation and subscription QA — 2026-12-01

Code under test: `c6a0b2fe71b040f063757b8390e4261328e2c345` on `commercial-v2`.

- The invitation UI now supports manual sharing: it stores the invitation in Development and provides a copyable message with the invitee email, role, preview URL, acceptance instructions, and expiry. It no longer attempts to send through the unconfigured invitation email provider.
- GitHub Actions for this commit: Build Khaled Finance **success**; Commercial v2 checks **success** (including migration safety, dependency audit, TypeScript/build, and production metadata checks).
- Cloudflare Pages Preview for this exact commit: **build and deploy success** at https://8cbcc61c.khaled-finance.pages.dev.
- Re-ran five rollback-only Development SQL regression scripts: **50/50 PASS** — invitations (10), commercial control-plane RLS/onboarding (20), subscription access expiry/grace (8), Paymob lifecycle (7), and duplicate-charge admin workflow (5).
- Post-test cleanup query: **0** QA Auth users, **0** QA organizations, and **0** QA invitations remain.
- Invitation security policy was rechecked directly: owner/platform-admin/invitee read policy is present; invitation acceptance requires a confirmed Auth email and exact invitee email match. No new database migration was needed for the UI change.
- This is database-level QA and CI evidence, not a live browser signup/invitation test. The user-facing signup confirmation email and real Paymob Sandbox checkout/callback still require external setup and end-to-end verification.
- No Production database, data, branch, or deployment was modified.


## Real-estate trigger tenant-scope hardening — 2026-12-01

Migration: `20261201190000_harden_real_estate_trigger_tenant_scope.sql`  
Commit: `72b630209acbd8acf48716898f179b423d7cf21f`

- Added explicit active-organization checks to reservation-to-sale conversion and receipt-to-installment allocation.
- Scoped reservation, deposit, refund, application, reversal, receipt, installment, account, transaction, and journal queries to the active organization where applicable.
- Preserved the liability-account balance guard before transferring a reservation deposit into sale revenue.
- Restricted direct API execution of the trigger functions; PostgreSQL trigger execution remains intact.
- Applied and recorded the migration on Development only as `harden_real_estate_trigger_tenant_scope` (version `20261201183358`).
- Post-migration catalog verification confirmed both functions remain SECURITY DEFINER with a fixed search_path and are not executable by PUBLIC, anon, or authenticated.
- Post-migration integrity checks returned zero mismatches for sale/unit organization, receipt/sale organization, allocation/installment organization, and allocation/receipt organization.
- GitHub Actions for commit `72b630209acbd8acf48716898f179b423d7cf21f`: Commercial v2 migration-safety and frontend build both **success**.
- Supabase Development security/performance/health checks completed. The remaining warning in this pass is leaked-password protection being disabled; enable it in Auth settings before production release.
- This verification is not a cross-tenant adversarial browser E2E test and does not authorize Production migration or deployment.
