# Mizan Doc commercial v2 — development validation status

Last verified: 2026-11-24  
Latest verified code commit: `551db923e595751f31b993419be515cbff64756e`  
Latest validation: 2026-11-24  
Branch: `commercial-v2`  
Pull request: [#1 — Commercial v2 foundation](https://github.com/zfrvvrsnw4-eng/khaled-finance/pull/1) (**draft; not merged**)

## Environment safety

- Development Supabase project: `buvaukrdvsxvfynwyoku` (`khaled-finance-commercial-dev`, ACTIVE_HEALTHY).
- Production Supabase project: `vfjplrmaduoxhgpcwtsr`.
- Commercial preview client is pinned in code to the isolated development project and ignores host-provided `VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY` overrides. A runtime project-reference guard fails closed if the pinned URL changes unexpectedly.
- No service-role or secret key is included in the browser client.
- Production database schema, migration history, and financial rows have not been modified by this commercial-v2 work.
- The production branch `main` has not been modified or merged.

## Latest build and deployment

- Code commit: `de3edc6014676ea56637761cfddafe7871068128`.
- GitHub Actions — `build`: **success**.
- GitHub Actions — `frontend-build`: **success**, including `npm audit --omit=dev --audit-level=high`; no high-severity production dependency finding blocked the run. TypeScript and Vite production build passed.
- GitHub Actions — `migration-safety`: **success**.
- Cloudflare Pages: **deployment succeeded** for the latest code commit. Development preview: https://commercial-v2.khaled-finance.pages.dev.
- The deployment is a development preview, not a production release. A green build and successful Pages deployment do not prove browser end-to-end behavior or commercial readiness.
- Separate Cloudflare Workers build for Worker `khaled-finance`: **failure** on the latest code commit (build ID `1c6651a6-b4c2-4403-a77f-0d6238a96b6a`). The repository contains no Worker entry point, Wrangler config, or Worker build workflow; Pages is the intended static frontend deployment in this branch. The Worker is separately configured in Cloudflare. Its dashboard build logs have not been inspected, so its owner and dependencies must be confirmed before changing or disabling it.
- Baseline response headers were added in `public/_headers`: `X-Content-Type-Options`, `Referrer-Policy`, `X-Frame-Options`, and restrictive `Permissions-Policy`. This is baseline hardening, not a complete security review.
- No live browser-based end-to-end test was performed against the preview in this verification pass.
- Portal backend error messages are now mapped to safe Arabic user-facing messages instead of returning raw backend error text.

## Database posture verified on development

- 37 public base tables; all 37 have Row Level Security enabled.
- Zero tables without RLS.
- Supabase Security Advisor: zero findings at the last recorded development scan.
- Supabase Health Advisor: zero findings at the last recorded development scan.
- 43 migrations applied; latest version `20261123161841`.
- Development database currently has zero Auth users, organizations, organization memberships, platform admins, and subscriptions.
- One active subscription plan exists: a 14-day trial plan (EGP 0, limits 2 users / 3 projects). Paid plan pricing and limits are not finalized.
- Ten manual regression suites were previously recorded as passing 96 checks on the isolated development database, with fixtures rolled back. These are database-level checks, not a fresh browser E2E run against this deployment.

## Current application scope

- Arabic-first signup/login and organization onboarding portal.
- 14-day trial creation is enforced by database-side onboarding logic.
- Organization membership roles: owner, accountant, operator, viewer.
- Invitation create/accept/revoke workflows exist in the UI and database; invitation email delivery remains manual because no email provider integration is configured.
- Selected organization ID is sent as request context and validated by the database. Financial client code uses the same pinned development Supabase client.
- The existing financial workspace is opened within the selected organization and receives the organization role.
- Platform administration UI is read-only; platform Owner account provisioning and administrative mutations are not completed.

## Release blockers — do not launch publicly yet

1. **Production migration history is not reconciled.** Production has 63 applied migration versions, development has 43, and 13 production-applied versions have no matching SQL file in either repository branch. The original SQL bodies were not found. Recover authoritative SQL and rehearse reconciliation on a restored copy; never invent placeholder migrations or run `db push` against production.
2. **No fresh browser end-to-end verification.** Signup, verified-email callback, login, organization creation, workspace switching, invitations, financial workflows, mobile layouts, and error states still require browser testing with dedicated test accounts.
3. **Development auth is not provisioned for acceptance testing.** The development project has zero Auth users, organizations, memberships, and platform admins. Create dedicated test identities only after email/auth settings are configured; no customer data should be used.
4. **Auth hardening settings.** Verify email confirmation, leaked-password protection, password-reset templates, redirect URLs, and abuse/rate-limit controls in Supabase Auth before public launch.
5. **Platform Owner provisioning.** The first Platform Owner identity and secure recovery procedure remain an out-of-band step. No Platform Owner exists in development.
6. **Billing is not implemented.** Paid plans, payment collection, renewals, refunds, provider webhooks, invoice handling, and billing administration are not ready. Do not advertise a paid subscription flow.
7. **Email delivery is incomplete.** Organization invitation emails and production-ready transactional email templates/provider are not integrated.
8. **Financial data migration is not rehearsed.** Development contains a schema rehearsal, not a production data copy. Full backfill, row-count comparison, relationship validation, trial-balance reconciliation, cash/investor/settlement/closure-payable reconciliation, backup restore test, and rollback rehearsal remain required.
9. **Distribution is incomplete.** Desktop/offline edition, sync/conflict handling, signed installers, Google Play package, and Apple App Store package/review are not complete.
10. **Commercial operations are incomplete.** Legal entity/contact details, terms, privacy notice, data export/deletion/retention process, support, monitoring, incident response, and operational backups need owner-approved content and implementation.
11. **Cloudflare Workers build.** The separate Worker build check failed; inspect its Cloudflare build logs and determine whether that Worker is part of the intended commercial architecture. Do not treat the successful Pages preview as proof that the Worker is healthy.

## Release rule

Keep PR #1 in draft. Do not merge it, deploy the commercial portal to production, run tenant migrations on production, or backfill production data until the blockers above are resolved, the migration rehearsal and accounting reconciliation are reviewed, and the owner explicitly approves a production rollout. Never weaken the development-project runtime guard to make a preview appear functional.

## Password recovery update — 2026-11-24

- The commercial portal now includes a forgot-password request, Supabase recovery-event handling, a new-password form, minimum 8-character validation, password confirmation, and an invalid/expired-link recovery path.
- Setup instructions and an end-to-end acceptance checklist are maintained in [AUTH_RECOVERY_SETUP.md](../../AUTH_RECOVERY_SETUP.md).
- The implementation is present on `commercial-v2`; frontend build and migration-safety checks passed for the preceding code commit before the setup documentation was added.
- This is not yet a verified end-to-end feature: the development Auth redirect allow-list, reset-email template, and SMTP delivery have not been confirmed, and no dedicated test identity exists.
- No Supabase Auth settings or user records were changed through this work. Production remains untouched.

## Independent verification — 2026-11-24 (branch head ff0b098)

The following checks were repeated read-only against the isolated development project and GitHub branch:

- GitHub Actions run Build Khaled Finance #372: success.
- GitHub Actions run Commercial v2 checks #334: success. The frontend job completed the production dependency audit, TypeScript/Vite build, and Mizan Doc PWA metadata checks; the migration-safety job passed.
- Development database inventory: 37 public base tables; all 37 have RLS enabled; zero public tables without RLS; 43 applied migrations.
- Development test-identity inventory: zero Auth users, organizations, organization memberships, platform admins, and subscriptions. This means account-based browser acceptance tests still cannot be run until a dedicated test identity and organization are provisioned.
- Supabase Security Advisor: zero findings. Supabase Health Advisor: zero findings.
- Read-only policy review confirmed: organization invitation reads are limited to organization owners, platform admins, or the invited email while the invitation is pending and unexpired; organization membership reads are limited to the member, organization owner, or platform admin; organization/subscription reads require active membership or platform-admin status; subscription writes are Platform Owner-only; user profile reads are self-only.
- Read-only function privilege review found no public SECURITY DEFINER function executable by anon or authenticated. The internal private SECURITY DEFINER functions are not executable by anon; authenticated execution remains granted for the internal application RPC/helper set. The live PostgREST exposed-schema configuration was not independently readable in this pass, so verify that the private schema is not exposed before public launch.
- No SQL writes, schema changes, migrations, user creation, or production access were performed during this verification.

### Still requiring external access or owner action

- The separate Cloudflare Worker build failure is not part of the successful Pages/frontend GitHub Actions jobs. Its Cloudflare build logs and purpose have not yet been inspected; do not disable or modify it without confirming its dependency and ownership.
- The preview's password-recovery and invitation-email flows still need a configured development Auth redirect allow-list, email template/provider, and dedicated test identity before end-to-end acceptance.
- PR #1 remains draft. Production and main remain untouched.


## Follow-up verification — 2026-11-24 (branch head 551db923)

This section supersedes earlier inventory statements above where they differ.

- GitHub Actions for branch head `551db923e595751f31b993419be515cbff64756e`: Build Khaled Finance **success**; Commercial v2 checks **success**. The latter includes frontend build, TypeScript/Vite production build, production dependency audit, Mizan Doc metadata validation, and migration-safety check.
- Development migration inventory: **51 migrations applied**, latest `20261124025736`.
- Current development identity/workspace inventory: **1 Auth user, 1 organization, 1 active membership, 1 subscription, 0 Platform Admin identities, and 0 user_profiles rows**. The organization is the real development workspace used for onboarding; it is not a QA fixture.
- The active workspace role is stored in `organization_members` and is the authorization source used by the commercial portal. The global `user_profiles` table has no database functions or Auth-user triggers referencing it, and currently exposes only self-read. Its role constraint is limited to legacy values `owner` and `operator`. Do not create a profile row merely to mirror the organization membership; determine and implement any future profile lifecycle separately.
- Read-only RLS inventory: all **37/37 public base tables** have RLS enabled; no public base table without RLS was found.
- Read-only SECURITY DEFINER privilege inventory: no public SECURITY DEFINER function was found executable by `anon` or `authenticated`.
- Supabase Health Advisor: **0 findings**.
- Supabase Security Advisor: **1 warning** — leaked-password protection is disabled. Enable it in Development Auth settings before public launch; no Auth settings were changed in this pass. [Supabase guidance](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).
- Supabase Performance Advisor: **112 informational unused-index findings**. This development database has very little workload; do not remove indexes on this evidence alone. Reassess after representative load testing.
- Manual SQL regression checks rerun during this pass: **17 passed** across financial RPC authorization/idempotency, organization-scope propagation, and scoped master-data updates. The commercial control-plane RLS suite did not pass verification: its original baseline assumptions conflicted with the existing development workspace, and the adjusted retry was blocked by safety checks. It remains unverified and must not be counted as passed.
- No SQL writes, migrations, Auth-user creation, schema changes, or production access occurred during this follow-up verification.
- PR #1 remains open and draft, with no merge. The main branch and Production Supabase project remain untouched.


## Documentation and CI follow-up — 2026-11-24 (branch head c5333364)

- The migration-history reconciliation document now records the read-only Production comparison: 63 applied Production versions, 101 SQL migration files on `commercial-v2`, 50 on `main`, and 13 Production-applied versions absent from both branches. Exact version/name pairs are listed in `docs/commercial/MIGRATION_HISTORY_RECONCILIATION.md`.
- GitHub Actions for commit `c53333646a1f0f53308ca145fef16fdaf3db7a04`: **Build Khaled Finance success**, **Commercial v2 checks (push) success**, and **Commercial v2 checks (pull request) success**. Migration-safety and frontend-build jobs completed successfully.
- PR #1 description now links to the exact migration reconciliation inventory. It remains open, draft, and unmerged.
- The Production comparison was read-only. No Production SQL writes, migrations, schema changes, data updates, or deployments were performed.


## Product-surface review — 2026-11-24 (read-only source review)

A source-level review of the current commercial portal navigation and section rendering identified these release-scope facts:

- The visible organization workspace currently exposes 11 sections: dashboard, projects, real-estate units, people/investors, investment agreements, settlements, accounts, financial transactions, journal entries, reports, and settings.
- Unknown/unimplemented section routes fall back to an explicit “not activated yet” placeholder rather than showing fabricated financial data.
- The settings screen currently stores language and display-density preferences on the current device. It explicitly notes that some financial-screen text remains Arabic, so English localization is not complete.
- The workspace UI includes project and real-estate operations, people, agreements, settlements, accounts, transactions, journal entries, reports, and trial balance. This source review is not an end-to-end verification of each financial workflow.
- A complete SaaS billing/plan management surface, payment provider and webhook lifecycle, and platform-owner administration console are not part of the 11-section organization workspace navigation and remain separate release gaps.
- The Cloudflare Worker build failure remains uninvestigated because no Cloudflare connector/API is available in this session. No Vercel tooling or deployment was used.
- Live browser E2E, password-recovery, invitation-delivery, and cross-role acceptance remain unverified. The commercial control-plane manual RLS SQL test remains unverified because running it requires temporary Auth-user writes and was previously blocked by safety checks. It was not retried.

No application code or database schema was changed in this source review. No production writes, migrations, deployments, or PR merge were performed.


## Journal relationship fix and latest verification — 2026-11-24 (branch head 1b53f5e9)

- Fixed the ambiguous PostgREST embeds reported in the settlement cash-account balance loader, account balance loader, trial-balance loader, and journal-entry detail loader.
- Development schema inspection confirmed two foreign-key paths between `journal_lines` and `journal_entries`: the legacy single-column FK `journal_lines_journal_entry_id_fkey` and the tenant-safe composite FK `tenant_journal_lines_journal_entry_id_fkey` on `(organization_id, journal_entry_id)`. All four affected embeds now explicitly select the tenant-safe FK by constraint name.
- GitHub Actions for commit `1b53f5e9069ef77624de32bb3cf7993ef762c929`: Build Khaled Finance **success**; Commercial v2 checks (push) **success**; Commercial v2 checks (pull request) **success**. Frontend TypeScript/build, production dependency audit, Mizan Doc metadata check, and migration-safety checks passed.
- Read-only Development inventory at this check: **51 applied migrations** (latest `20261124025736`); **1 Auth user, 1 organization, 1 active membership, 1 subscription, 0 Platform Admin identities**; **0 accounts, 0 projects, 0 people, 0 agreements, 0 transactions, 0 journal entries, and 0 journal lines**. The empty financial tables mean no real financial balance or settlement workflow can be reconciled yet.
- Supabase Health Advisor: **0 findings**. Security Advisor: **1 warning**, leaked-password protection disabled. This Auth setting requires owner action in the Development dashboard; it was not changed here.
- The source-level query fix has passed build/CI, but a live browser/API acceptance test of the four affected screens and a verified Pages deployment for this exact commit have not yet been performed. Do not call the user-reported issue closed until those checks pass.
- PR #1 remains open, draft, and unmerged. Production and `main` remain untouched. No SQL writes, migrations, schema changes, financial data writes, or Production access were performed for this fix.

## Owner-capital ledger and settlement regression — 2026-11-24

This section records the latest Development-only validation of the owner participation implementation. It supersedes earlier statements that the owner-capital ledger and settlement integration were still pending.

- Development migration inventory: **63 applied migrations**, latest version `20261124150216`.
- Owner-capital movement ledger is present with tenant-scoped read access, no direct authenticated insert/update/delete grants, immutable posted rows, request idempotency, reversal linkage, and journal-entry linkage.
- The project screen includes owner opening-balance confirmation, contribution/withdrawal entry, movement history, reversal actions, current owner-capital ratio review, and investor-capital comparison.
- Settlement preparation requires confirmed owner-capital basis and active agreements backed by actual posted investor investment capital. It snapshots owner capital, investor capital, participation percentage, investor pool percentage, and distribution methods at the settlement cutoff.
- The settlement routine uses the same owner participation percentage for profit and loss. The developer share remains a separate amount from each investor's profit after recovery of that investor's opening loss; it is not treated as owner capital.
- Project closure stores owner-capital profit entitlement separately from the developer/owner entitlement. The owner's capital principal must be returned before closure, while owner-capital profit and developer entitlement remain accrued separately and are not paid automatically during periodic settlements.
- Three Development SQL regression files were executed successfully, each using a single transaction and ending in `ROLLBACK`:
  - `project_owner_capital_ledger_manual.sql`: **passed** — opening-basis confirmation, contribution, withdrawal, reversal, idempotent retry, insufficient-balance rejection, immutable ledger, and balanced journal posting.
  - `owner_capital_settlement_distribution_manual.sql`: **passed** — owner/investor profit and loss allocation, separate developer share, historical loss recovery, cutoff snapshots, and rounding/remainder behavior.
  - `owner_capital_closure_entitlements_manual.sql`: **passed** — closure eligibility, separate owner-capital/developer entitlements, post-closure payout, idempotent payout retry, and reversal.
- An additional isolated rollback simulation confirmed the 50/50 owner/investor split for a 2,000 EGP profit and a 2,000 EGP loss when each side contributes 1,000 EGP; the investor's 10% developer share remained separate from the investor's 900 EGP net profit.
- Supabase Health Advisor: **0 findings**. Security Advisor: **1 warning**, leaked-password protection remains disabled and requires owner action in Development Auth settings. Performance Advisor's unused-index notices remain informational and are not grounds for index removal without workload evidence.
- These are database-level tests. No live browser E2E or fresh Cloudflare Pages deployment verification has been completed for this latest UI/database integration. Do not start the user's real accounting trial yet.
- PR #1 remains **draft and unmerged**. Production Supabase and `main` remain untouched.


## Owner capital workstream update — 2026-11-24 (supersedes earlier 51-migration snapshot)

- Development project only: 64 applied migrations, latest `20261124150455`; all applied versions have matching SQL files in `commercial-v2`.
- The owner-capital ledger and project UI are implemented with guarded opening-balance confirmation, dated contributions/withdrawals, idempotent RPCs, balanced journal posting, immutable movement history, and reversals.
- Settlement calculations now use actual net posted owner capital and actual investor investment transactions less withdrawals at the settlement cutoff. Contractual agreement capital is retained separately from actual capital in snapshots.
- Owner participation percentage is applied identically to project profit and loss. Investor distribution methods remain separately configurable for the remaining investor pool.
- Owner-capital losses carry forward independently and are recovered from later owner-capital profit. The developer cut remains a separate entitlement based only on investor profit after investor loss recovery.
- Project closure requires owner principal to be returned and keeps developer profit due separate from owner-capital profit due. The owner-capital closeout payment ledger supports idempotency and reversals.
- Four Development-only manual SQL tests passed inside rollback transactions:
  - `project_owner_capital_ledger_manual.sql`
  - `owner_capital_settlement_distribution_manual.sql`
  - `owner_capital_closure_entitlements_manual.sql`
  - `owner_capital_investor_validation_manual.sql`
- QA fixture inventory returned to zero after tests.
- CI head `5a3400908372771062ac088f8a3fd0beb035bb49`: Build Khaled Finance success; Commercial v2 checks success (frontend build, dependency audit, product metadata, migration safety).
- Health Advisor: 0 findings. Performance Advisor: 0 unindexed foreign keys; unused-index findings remain informational and no indexes were removed based on the low-workload development profile.
- Security Advisor: one outstanding warning, leaked-password protection disabled. Enable in Development before public onboarding.
- Direct client writes to owner-capital basis fields, movements, snapshots, and closeout payment history are blocked; approved snapshots are immutable.
- No browser/API end-to-end acceptance test or fresh Cloudflare Pages deployment verification has been completed. Do not invite real users or declare the product ready for live financial operations yet.
- PR #1 remains open and Draft. Production and `main` remain untouched.


## Final owner-capital validation update — 2026-11-24

- Development now has **67 applied migrations**, latest `20261124151804`; every applied version has a matching migration SQL file on `commercial-v2`.
- Settlement preparation supports fully owner-funded projects (100% owner participation) when owner capital is positive and investor capital is zero. It rejects projects with no actual capital, negative investor balances, or positive investor capital without an agreement covering the settlement period.
- The settlement distribution regression now also covers owner-only projects and distinguishes contractual agreement capital from actual posted investor contributions.
- Latest verified code/test head: `014b0de21939a153b2412cf74abeb216f5d453a1` — Build Khaled Finance and Commercial v2 checks both passed (frontend build, dependency audit, Mizan Doc metadata, and migration safety). The current follow-up is documentation-only.


## Terminology update — 2026-11-24

The separate profit entitlement is named the **developer profit share** throughout the product. Its calculation and closeout timing are unchanged: it is agreed per investor, applies only to that investor's profit after prior-loss recovery, is not calculated on project-wide profit or capital, and remains accrued until project closeout. The developer share is separate from the project owner's actual capital participation and profit/loss allocation.


## Developer-share terminology rollout — 2026-11-24

- Renamed agreement and settlement fields from the previous internal identifiers to `developer_profit_share_pct` and `developer_profit_share`; project closeout now stores the entitlement in `developer_profit_due`.
- The old loss-only project field is now explicitly marked `legacy_developer_loss_share_pct`; its historical values are preserved and it is not used as owner capital or in the current v2 settlement calculation.
- New settlement entitlement rows use `party_type='developer'`. Historical `party_type='owner'` rows remain supported for existing approved records and closeout calculations.
- Updated Arabic portal labels, agreement forms, settlement details, closeout/payout messages, and current manual SQL regressions to use “المطوّر”.
- The four Development-only manual SQL regressions were rerun after the schema rename and all passed in rollback transactions; QA fixtures returned to zero.
- Development migration history is 67/67 represented by matching files on `commercial-v2`. Both Build Khaled Finance and Commercial v2 checks passed on the latest branch head `eb910d75f802b7e1c073f257d5cbb44a2cc10ed6` (frontend build, dependency audit, Mizan Doc metadata, and migration safety).


## Latest validation snapshot — 2026-11-24 17:42 Cairo time

- Development database has 67 applied migrations; all 67 versions have matching SQL files on `commercial-v2`, latest `20261124151804`.
- The four owner-capital/developer-share manual SQL regressions passed again after the rename, each within rollback-only transactions.
- Schema checks show no remaining `baba_*`, `parent_*`, `owner_profit_due`, or Arabic “الوالد” references in active public financial columns/functions. Historical migration files remain immutable audit history.
- Latest CI is green on `eb910d75f802b7e1c073f257d5cbb44a2cc10ed6`.



## Verification correction — 2026-11-24 (branch head 6c8d07cafb8835670ffc9bd6e8dfc834349aaa1e)

This section supersedes the earlier “Latest validation snapshot” for current branch/CI/advisor status. Earlier dated sections are retained as historical records.

- Current branch head at verification: `6c8d07cafb8835670ffc9bd6e8dfc834349aaa1e`.
- GitHub Actions run 45450264720 — Build Khaled Finance: **success** (build job completed).
- GitHub Actions run 45450264576 — Commercial v2 checks: **success** (migration-safety and frontend-build jobs completed).
- Development Supabase advisors, freshly queried read-only:
  - Health Advisor: **0 findings**.
  - Performance Advisor: **0 unindexed foreign-key findings**. It reports **114 informational unused-index findings** in this low-workload development environment; no indexes were removed.
  - Security Advisor: **1 warning** — leaked-password protection is disabled. Enable it in Development Auth settings before public onboarding.
- Cloudflare Pages deployment for this exact branch head **succeeded** (deployment `176d1169-d17c-4bff-aa74-bf68adee224f`). Preview URL: https://176d1169.khaled-finance.pages.dev ; branch alias: https://commercial-v2.khaled-finance.pages.dev. This confirms deployment status, not browser end-to-end behavior.
- Live browser/API end-to-end acceptance remains unverified. Green CI confirms the build and static/migration checks only; it does not certify runtime financial workflows.
- PR #1 description was refreshed with the current validation state and remains **Draft, open, and unmerged**.
- No Production Supabase writes, migrations, schema changes, deployments, or `main` changes were made during this verification.


## Deployment and CI completion — 2026-11-24 (branch head d25667530967305cff6ccba8f3c3f927887dbb1a)

- Cloudflare Pages deployment for this exact commit succeeded: deployment `176d1169-d17c-4bff-aa74-bf68adee224f`.
- Immutable preview: https://176d1169.khaled-finance.pages.dev
- Branch preview alias: https://commercial-v2.khaled-finance.pages.dev
- GitHub Actions run 45450264720 (Build Khaled Finance): **success**.
- GitHub Actions run 45450264576 (Commercial v2 checks): **success** — frontend-build and migration-safety both completed successfully.
- The separate Cloudflare Workers build failures visible in earlier PR deployment comments are distinct from this successful Cloudflare Pages deployment. Their logs/purpose remain uninvestigated; do not modify or disable that Worker without confirming ownership and dependencies.
- Live browser interaction and real auth/email/accounting acceptance are still not verified. Pages deployment plus CI success is not a release certification.
- PR #1 remains Draft and unmerged. Production Supabase and `main` remain untouched.


## Tenant-isolation and view-security review — 2026-11-24 (Development read-only)

- Development database inventory: **40/40 public base tables have RLS enabled**; no public base table without RLS was found.
- All **5/5 public views** are configured with `security_invoker=true`; no public view without that option was found. This addresses the default view-owner RLS bypass concern for these views.
- Read-only authenticated-role simulation using the existing development Organization Owner identity:
  - With the member's own organization ID in the request header, the database resolved the active organization and `organization_owner` role. The member could see the single existing project in that organization.
  - With a non-member organization ID in the request header, the organization resolver returned `NULL` and the simulated authenticated role saw **0 projects and 0 accounts**.
  - The test was wrapped in a transaction and rolled back; no data was changed.
- No public-schema SECURITY DEFINER function was found executable by `anon` or `authenticated`. Internal `private` schema SECURITY DEFINER functions are executable by `authenticated`, while `anon` has no schema usage. The live PostgREST exposed-schema configuration could not be read through the available project interface; verify that `private` is not included in exposed API schemas before public launch.
- This project currently has only **one organization and one active membership**, so a true two-tenant cross-organization isolation test cannot yet be completed. The invalid-organization-header negative test is useful evidence but is not a substitute for two independently authenticated tenant users.
- Latest Development advisors re-run: Health **0 findings**; Security **1 warning** (leaked-password protection disabled); Performance **0 unindexed foreign keys** and **114 informational unused-index notices**. No indexes were removed.
- No schema changes, SQL writes, migrations, user creation, production access, or deployment were performed for this review.
- PR #1 remains Draft and unmerged; Production and `main` remain untouched.


### Direct table-grant review — 2026-11-24

- Read-only privilege inventory confirms the authenticated role has **no direct INSERT/UPDATE/DELETE grants** on core accounting ledgers and posted financial records, including accounts, transactions, journal entries/lines, settlement allocations/payments, owner-capital movements, project closure records/payments, and audit logs.
- A small set of master-data tables has INSERT grants, paired with tenant/role-scoped RLS insert policies (projects, people, project units, agreements, unit reservations, unit sales, and draft settlements). Relevant update operations are exposed through scoped policies or controlled database functions.
- `organization_members` and `organization_invitations` have table-level DML grants for the authenticated role, but their current RLS inventory contains read policies only and no INSERT/UPDATE/DELETE policies. Therefore those direct writes remain denied by RLS; membership and invitation mutations must go through their guarded SECURITY DEFINER workflows.
- This was a privilege/policy catalog review, not a destructive DML attempt. No rows or schema objects were changed.


### SECURITY DEFINER helper audit — 2026-11-24

- Reviewed the authenticated-executable `private` SECURITY DEFINER function inventory and the implementation of the high-impact tenant/role helpers and financial RPC wrappers.
- Financial mutation entry points reviewed in this sample call `require_financial_record_org` for the target record (and related records where applicable), check a signed-in user, and enforce an organization role directly or through the guarded owner-capital posting helper. The owner-capital reversal wrapper filters by the current organization and delegates to the posting function, which checks organization owner/accountant permission.
- Organization onboarding requires a verified email and prevents a second active owned organization for the same account. Invitation creation/revocation checks organization-owner membership; acceptance verifies the signed-in user's confirmed email matches the pending, unexpired invitation.
- RLS policy catalog scan found **no INSERT/UPDATE policy with a missing or unconditional `WITH CHECK`** in the public schema.
- **Important unresolved API exposure check:** the `authenticated` database role has `USAGE` on schema `private` and EXECUTE on its helper functions; `anon` has no schema usage. Supabase project metadata available to this review does not expose the Data API's configured schema allow-list. The repository does not contain a `supabase/config.toml` to verify it either. If `private` is included in the Data API exposed schemas, helper RPCs such as `financial_record_organization_id` (which can resolve an organization ID from a supplied financial record ID without checking membership) become directly callable by authenticated clients. **Do not launch until the Data API allow-list is confirmed to exclude `private`.** If the schema is exposed, revoke direct authenticated EXECUTE on internal helpers and retain only the intended RPC entry points, then regression-test all callers.
- This was a read-only catalog/source audit. No grants, schema objects, policies, rows, or migrations were changed.


### Public RPC surface and SECURITY DEFINER hardening — 2026-11-24

- Enumerated all public-schema functions and effective EXECUTE privileges. No public `SECURITY DEFINER` function is executable by `anon` or `authenticated`; trigger-only definer functions and the restricted journal-reversal function remain non-callable directly by those roles.
- The authenticated application RPC surface consists of `SECURITY INVOKER` wrappers delegating to guarded `private` functions. The inspected financial wrappers route to tenant-scoped/role-checked implementations; legacy transaction overloads without request idempotency are not executable by authenticated clients.
- All current public/private `SECURITY DEFINER` functions have an explicit function-level `search_path`; none was found relying on the caller's default search path.
- The policy catalog scan found no write policy missing a `WITH CHECK` expression and no unconditional `WITH CHECK (true)`.
- GitHub Actions for documentation/security-audit commit `3781a67e3ea8f607cce40493940c32da270b8ca1`: **Build Khaled Finance success** and **Commercial v2 checks success**. This commit changes validation documentation only; it does not alter application code or database schema.
- The private-schema Data API exposure question remains a launch blocker pending confirmation in Supabase Dashboard. No privilege changes were made.

## Frontend-to-database authorization audit — 2026-11-24

- The owner confirmed in the Supabase **Development → Data API → Exposed schemas** settings that `public` and `graphql_public` are enabled while `private` is not exposed. This is a dashboard-confirmed configuration, not a setting changed by this audit. Keep `private` excluded.
- A source-to-database inventory of the current `src/App.tsx` and `src/CommercialPortal.tsx` found 24 distinct frontend RPC names. All 24 have matching public-schema functions in Development; each matching public function grants `EXECUTE` to `authenticated`, denies it to `anon`, and is `SECURITY INVOKER` (the project financial result reader is also invoker with an explicit search path).
- The internal `private` SECURITY DEFINER functions still have authenticated EXECUTE grants in PostgreSQL. Their non-exposure depends on the confirmed Data API allow-list. Do not add `private` to Exposed schemas. A future change to this setting requires a renewed function-privilege audit.
- Reviewed frontend direct-write paths against Development column grants and RLS policies for accounts, agreements, people, projects, project settlements, project units, unit reservations, and unit sales. The inspected writes have corresponding column privileges and tenant/role-scoped policies; no mismatch was identified in these paths.
- The project owner-capital basis trigger rejects client-supplied opening-basis values on INSERT and rejects direct changes to those fields on UPDATE. Approved RPC workflow remains the intended path.
- Unit reservation transitions are guarded: cancellation requires full deposit refund; conversion requires all net deposits to be applied. Unit-sale lifecycle triggers restrict status transitions and prevent cancellation when receipts/installments/deposit applications remain unresolved.
- This is a source/catalog/policy review only. It does not replace authenticated HTTP/API execution tests, two-tenant isolation testing, or full browser acceptance. No SQL writes, migrations, user creation, or Production operations were performed during this audit.
- GitHub Actions for the branch head before this documentation update (`526d4ad3903ff1e2d75bffcd21ef58750bee92fe`): Build Khaled Finance **success**; Commercial v2 checks **success**.
- PR #1 remains Draft and unmerged. Production and `main` remain untouched.


## Development verification update — 2026-12-01

This update records the latest confirmed Development-only work and supersedes earlier CI/test counts where they differ.

- GitHub Actions retry on the same commit `5ddfe7d6fa99017d13a9305f21098cb3c7ca4923` completed successfully without changing the GitHub plan or workflow configuration:
  - Build Khaled Finance run `46540566480`: **success**; checkout, Node setup, dependency install, and application build all completed.
  - Commercial v2 checks run `46540566466`, retry attempt 2: **success**; frontend build, production dependency audit, TypeScript/Vite build, Mizan Doc PWA metadata verification, and migration-safety check all completed.
  - The initial attempts had failed with no step records; the retry executed normally. This does not establish the exact cause of the first failure, but it provides no evidence that a GitHub Pro upgrade is required.
- Development-only rollback SQL suites now have **76 explicitly reported PASS assertions** across previously verified financial authorization, tenant propagation, composite-FK, control-plane, organization-context, scoped-master-data, and tenant read/write isolation checks. The latest reruns added:
  - `commercial_org_context_manual.sql`: **8/8 PASS**.
  - `scoped_master_data_updates_manual.sql`: **8/8 PASS**.
  - `tenant_readonly_rls_manual.sql`: **20/20 PASS**.
- The tenant read/write isolation test was strengthened so three UPDATE-denial checks now inspect affected-row counts and also treat PostgreSQL permission-denied responses as blocked writes. The revised script was rerun successfully on Development; all 20 assertions passed. The QA transaction ended with `ROLLBACK`.
- Four additional owner-capital regression scripts (`owner_capital_investor_validation_manual.sql`, `owner_capital_settlement_distribution_manual.sql`, `project_owner_capital_ledger_manual.sql`, and `owner_capital_closure_entitlements_manual.sql`) were rerun on Development and returned no SQL errors; their scripts emit no explicit result rows, so they are not included in the 76 explicit PASS count.
- These tests use temporary QA fixtures and rollback transactions. They do not certify browser-level behavior, email delivery, live payment processing, backup/restore, or Production readiness.
- The Development Security Advisor still reports the leaked-password-protection warning because that control is not included in the current Free plan. Do not treat CAPTCHA as a substitute, and do not upgrade solely to clear the warning without evaluating the wider launch controls.
- PR #1 remains open, Draft, and unmerged. Production Supabase and `main` remain untouched. No Production deployment or live Paymob payment was performed.


### CI and preview confirmation — 2026-12-01

- Latest documentation/test branch head: `07d4503a7e5a6446ec7c86445b8f8aa4dd31bd0e`.
- GitHub Actions run `46542109389`: **success**. Both migration-safety and frontend-build passed, including production dependency audit, TypeScript/Vite build, and Mizan Doc metadata verification.
- Cloudflare Pages preview deployment `ace75a6c-044c-429c-8c48-4d60ffde3fb9`: **success** for the same commit. Preview URL: https://ace75a6c.khaled-finance.pages.dev. The `commercial-v2` branch alias also points to this preview deployment. This is not the Production branch or Production Supabase project.

### Security Advisor clarification — 2026-12-01

- The current Development Security Advisor reports **two warnings**, not one:
  1. Leaked-password protection disabled — unavailable on the current Supabase Free plan.
  2. `public.admin_activate_subscription(uuid,text,text)` is a SECURITY DEFINER RPC executable by authenticated users. Source inspection confirms it rejects calls unless `auth.uid()` is present and `private.is_platform_owner()` returns true, requires a 5–500 character audit reason, validates the active plan and organization, and writes an audit log. This is an intentionally privileged platform-owner operation, but the Advisor warning remains open and the function must receive a dedicated negative/positive authorization test before public release. It was not modified or made publicly callable by anon.
- No grants, policies, functions, Auth settings, migrations, or Production resources were changed during this security review.


### Platform-owner RPC authorization probe — 2026-12-01

- Development currently contains one `platform_admins` row with role `owner`. The identity and its recovery/ownership process still require owner confirmation before public operations; this count alone does not establish that provisioning is complete.
- A rollback-only authenticated-role probe produced **2/2 PASS**:
  - The recorded platform-owner identity passed the role guard and proceeded to the active-organization validation, where the intentionally nonexistent QA organization was rejected.
  - A synthetic non-owner identity was rejected with `Platform owner permission required`.
- The probe used a nonexistent organization ID and rolled back. It did not activate or modify any subscription.


### Invitation and legacy tenant-isolation regression suites — 2026-12-01

- `commercial_invitations_manual.sql`: **10/10 PASS**. The original fixture omitted a valid subscription, so invitation creation was blocked by the intended subscription guard. The test fixture now seeds a rollback-only Professional monthly subscription before creating invitations. Authorization and business rules were not changed.
- `commercial_legacy_tenant_rls_manual.sql`: **23/23 PASS**. Its original trial-plan fixture had a two-seat limit but the test exercises four roles. The fixture now creates a temporary QA-only four-seat plan inside the test transaction; the plan and all tenant fixtures are rolled back. This preserves the real product's three-seat plan limits.
- The two corrected suites now cover invitation create/accept/revoke and email binding, role escalation prevention, cross-tenant read/write isolation, legacy financial rows, views, and cross-tenant foreign-key enforcement.
- Explicitly reported PASS assertions accumulated in this validation log: **111** (previously recorded 78 plus these 33 new assertions). This is a count of manual Development SQL assertions, not a full production-readiness certification.


### Subscription seat-limit regression — 2026-12-01

- Added `supabase/tests/subscription_member_limits_manual.sql`.
- Development rollback run: **4/4 PASS**.
  - Trial allows two active members and rejects a third.
  - Professional allows three active members and rejects a fourth.
- No product limits or production data were changed. All QA users, organizations, subscriptions, and memberships were rolled back.
- Explicitly reported PASS assertions in this validation log: **115** (111 previously recorded plus these four).


- Post-test cleanup verification on Development returned zero residual QA users (`@kfinvalid.test`), zero QA organizations, zero temporary `qa_*` plan rows, and zero QA invitations.

### Subscription expiry and grace-period regression — 2026-12-01

- Added `supabase/tests/subscription_expiry_access_manual.sql` to exercise the Development database access guard with rollback-only fixtures.
- Development run: **7/7 PASS**:
  - Active 14-day trial permits financial access; expired trial denies it.
  - Active paid period permits access; expired paid period denies it.
  - `past_due` permits access only during the seven-day grace period; after that it denies access.
  - Cancelled subscriptions deny access even when the stored period-end timestamp is in the future.
- All Auth, organization, membership, and subscription test fixtures were rolled back. No existing organization, subscription, financial data, or Production resource was modified.
- Explicitly reported Development SQL assertions: **122** (115 previously recorded plus these seven). This remains database-level QA, not browser E2E or Production certification.

### Subscription plan-feature enforcement regression — 2026-12-01

- Added `supabase/tests/subscription_plan_features_manual.sql` and ran it on Development with rollback-only fixtures.
- **5/5 PASS**:
  - Starter allows standard projects.
  - Starter rejects real-estate projects and investment transactions at the database trigger layer.
  - Professional allows real-estate projects and investment transactions.
- This verifies server-side entitlement enforcement in addition to the UI's existing feature-aware navigation and action guards. It does not constitute a browser end-to-end test.
- All synthetic Auth, organization, membership, subscription, project, and transaction records were rolled back.
- Explicitly reported Development SQL assertions: **127** (122 previously recorded plus these five). Production remains untouched.

### Subscription project-count enforcement regression — 2026-12-01

- Added `supabase/tests/subscription_project_limits_manual.sql` and ran it on Development with rollback-only fixtures.
- **4/4 PASS**:
  - Starter permits five projects and rejects the sixth.
  - Professional permits thirty total projects and rejects the thirty-first.
- This confirms the project cap is enforced by the database trigger, not only by the frontend. All test Auth, organization, membership, subscription, and project rows were rolled back.
- Explicitly reported Development SQL assertions: **131** (127 previously recorded plus these four). No Production changes.



### Paymob duplicate-capture protection — 2026-12-01

- Development migration `20261201003506_detect_paymob_duplicate_charges.sql` adds a restricted duplicate-capture alert ledger and updates the Paymob payment processor.
- A distinct second successful provider transaction for an already-succeeded order is classified as `duplicate_charge_detected` and creates a `requires_review` alert. It does not extend the subscription or overwrite the first captured transaction ID.
- Rollback-only Development regression: **6/6 PASS** across failed retry, first success activation, identical callback idempotency, duplicate alert creation, preservation of the original payment, and billing-event classification.
- Alert table RLS is enabled; direct SELECT is denied to anon/authenticated and available to service_role only.
- Cleanup verification: zero residual QA organizations, payment orders, billing events, and duplicate-charge alerts.
- This is an alert and manual reconciliation control, not an automated refund workflow. Provider-side Sandbox checkout/webhook and refund behavior remain untested because Sandbox credentials are not configured.
- No Production migration, payment setting, or deployment was changed.

- Cumulative explicitly reported Development SQL assertions after the six Paymob lifecycle/duplicate-capture checks: **137 PASS** (131 prior assertions + 6 new assertions). This total excludes the user's separately reported successful UI workflow tests and does not imply Production certification.


### Paymob alert administration hardening — 2026-12-01

- Platform-owner-only alert review UI and RPC workflow are implemented on `commercial-v2` / Development.
- SECURITY DEFINER implementations are in the private schema; public PostgREST RPC wrappers are SECURITY INVOKER. Direct client access to the alert table remains denied by grants and an explicit deny-all RLS policy.
- Rollback-only Development regression after hardening: **5/5 PASS** for list, review/refund recording, audit logging, direct-read denial, non-owner denial, and database-enforced refund evidence.
- Cumulative explicitly reported Development SQL assertions: **142 PASS** (137 prior + 5 latest). User-accepted financial/settlement/closure/archive UI tests are separate and not counted here.
- No Production changes. No live Paymob transaction or refund.


### Platform-admin RPC hardening — 2026-12-01

- The manual subscription activation SECURITY DEFINER implementation was moved to the non-exposed `private` schema; the public RPC is now a SECURITY INVOKER wrapper preserving the same platform-owner guard and audit behavior.
- Rollback-only Development authorization regression: **3/3 PASS** — owner activation/audit, non-owner denial, and no subscription mutation on denied requests. Repeatable test: `supabase/tests/platform_subscription_activation_manual.sql`.
- Cumulative explicitly reported Development SQL assertions: **149 PASS** (146 prior + 3 additional callback replay/second-capture reconciliation assertions). This count is separate from user-accepted financial/settlement/closure/archive UI tests.
- Latest Supabase Security Advisor reports **one warning only**: leaked-password protection is disabled on the Free project. It reports no exposed SECURITY DEFINER findings and no RLS-without-policy findings after the explicit deny policy was added to the private reversal ledger. No Auth setting was changed.
- No Production changes or live payment/refund operations.

- Paymob replay regression: a new callback event carrying the original captured transaction ID is now classified as `subscription_payment_replayed`, not a duplicate charge; the updated lifecycle suite passes **7/7**.


### Paymob callback replay distinction — 2026-12-01

- Repeated callback for the original captured transaction is now distinguished from a second successful capture. Only a different successful transaction ID creates a duplicate-capture alert; neither case extends the subscription twice.
- Regression test: **3/3 PASS**, rollback-only. Explicit Development SQL assertions now total **145 PASS** (142 prior + 3 latest). This excludes the user's separate acceptance of financial, settlement, closure and archive tests.
- Latest migration `distinguish_paymob_callback_replay` is applied in Development. Production remains untouched.

- Additional independent replay-vs-capture regression: `supabase/tests/paymob_callback_replay_vs_duplicate_charge_manual.sql` passed **3/3** in a rollback-only Development run.


- Paymob duplicate-alert workflow guardrail regression: **4/4 PASS** (invalid transition, too-short note, premature refund confirmation, over-refund amount). Explicit Development SQL assertions now total **149 PASS** (145 prior + 4 latest). All latest test fixtures rolled back; no real customer or payment records changed.
