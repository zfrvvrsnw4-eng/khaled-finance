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
