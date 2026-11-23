# Khaled Finance commercial v2 — development validation status

Last verified: 2026-11-24  
Latest reviewed commit before this status update: `86ab43a464aeb3600580dcc6b0362eac3b919505`  
Branch: `commercial-v2`  
Pull request: [#1 — Commercial v2 foundation](https://github.com/zfrvvrsnw4-eng/khaled-finance/pull/1) (draft)

## Environment safety

- Development Supabase project: `buvaukrdvsxvfynwyoku` (`khaled-finance-commercial-dev`, ACTIVE_HEALTHY).
- Production Supabase project: `vfjplrmaduoxhgpcwtsr`.
- All recent database inspection and validation was confined to the development project.
- Production was not modified, migrated, written to, or deployed from this work.
- The commercial branch keeps a runtime guard that refuses to initialize Supabase if the resolved URL is not the approved development project.

## Latest verified CI and deployment

- GitHub Actions workflow run `45287842528` — frontend build: **success**.
- GitHub Actions workflow run `45287842480` — frontend build and migration safety: **both jobs success**.
- Combined commit status for `86ab43a464aeb3600580dcc6b0362eac3b919505`: Vercel **success**.
- Vercel preview: https://khaled-finance-git-commercial-v2-khaled-finance.vercel.app
- Cloudflare Pages preview: https://commercial-v2.khaled-finance.pages.dev
- These are development previews, not production releases. A successful build/deployment does not establish end-to-end or commercial readiness.

## Database posture verified on development

- 37 public base tables; all 37 have Row Level Security enabled.
- Zero tables without RLS.
- Supabase Security Advisor: zero findings.
- Supabase Health Advisor: zero findings.
- 43 migrations applied; latest version `20261123161841`.
- Development database currently has zero Auth users, organizations, organization memberships, platform admins, and subscriptions.
- One active subscription plan exists: a 14-day trial plan (EGP 0, limits 2 users / 3 projects). Paid plan pricing and limits are not finalized.
- The migration-safety workflow passed its static scan. This is not a substitute for a production migration rehearsal.

## Preview connection warning

The preview recently displayed “هذه ليست بيئة التطوير المعتمدة” and disabled registration/writes. In `src/lib/commercialSupabase.ts`, `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` override the safe development defaults when present. The warning means the URL resolved by the deployed preview did not identify the approved development project. The exact Vercel environment-variable values cannot be inspected through the currently connected GitHub/Supabase access. Correct the Vercel **Preview** environment variables to the development project only, then redeploy the preview. Do not set production environment variables to the development project and do not weaken the runtime guard.

## Scenarios previously executed against development

The repository's earlier validation record reports the following scenarios passed with temporary users/organizations and rolled-back fixtures:

1. Verified-email signup creates an owner membership and a 14-day trial; unverified signup is rejected; duplicate active owned organization is rejected.
2. Owner invitation creation, invitee visibility/acceptance, and resulting role membership.
3. Tenant isolation, profile privacy, and viewer write denial.
4. Balanced accounting journals, cash/capital balances, and request-ID idempotency.
5. Investor/parent settlement and project closure sequencing, including parent share calculated only on investor profit and paid only after closure.
6. Subscription access enforcement for trial, active, past-due grace, expired, and suspended states.
7. Accountant/operator/viewer role separation at the database boundary.

These are database-level test results documented by the project; a fresh full browser end-to-end run has not yet been demonstrated after the latest deployment.

## Release gates still open

- **Preview environment configuration:** Vercel Preview environment variables must be corrected to the approved development project. Vercel settings are not accessible through the currently connected tools.
- **Production migration history is not reconciled:** production has 63 applied versions, development has 43, and 13 production-applied versions have no matching SQL file in either repository branch. Their original SQL bodies were not found in current GitHub path history. Do not guess or create placeholder migrations. Recover the authoritative SQL and rehearse reconciliation on a restored copy before any production rollout. The repository is not yet a complete clean-project bootstrap.
- **Browser end-to-end tests:** registration, login, organization creation, workspace switching, invitations, all accounting workflows, and mobile/responsive behavior still need fresh browser verification.
- **Billing:** paid plan names/pricing, payment collection, renewals, refunds, provider webhooks, and billing administration are not implemented. The platform dashboard remains read-only.
- **Email:** invitation email delivery and production email verification templates/provider configuration are not integrated.
- **Platform Owner:** initial Platform Owner account provisioning remains an explicit out-of-band step; no Auth users or platform admins exist in the development project at this verification.
- **Distribution:** local/offline distribution, full English localization, and Google Play / Apple App Store packaging and review are not complete.
- **Commercial/legal operations:** terms, privacy policy, data retention/export/deletion workflows, support process, and operational monitoring need completion before public sale.

## Release rule

Keep PR #1 in draft. Do not merge it, apply tenant migrations to production, or deploy the commercial portal to production until the release gates above are resolved and production migration reconciliation is separately reviewed. Never weaken the development-project runtime guard to make a preview appear functional.
