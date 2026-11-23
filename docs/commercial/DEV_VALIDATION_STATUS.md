# Khaled Finance commercial v2 — development validation status

Last verified: 2026-11-23  
Latest reviewed commit: `caef66d4c91c17a9d6e4a4b67911582b61d21607`  
Branch: `commercial-v2`  
Pull request: [#1 — Commercial v2 foundation](https://github.com/zfrvvrsnw4-eng/khaled-finance/pull/1) (draft)

## Environment safety

- Development Supabase project: `buvaukrdvsxvfynwyoku`.
- Production Supabase project: `vfjplrmaduoxhgpcwtsr`.
- All migrations and test fixtures in this work were confined to the development project.
- Production was inspected read-only. No production migration, write, data backfill, or deployment was performed.
- All temporary SQL test fixtures were enclosed in transactions and rolled back. The development financial/control-plane tables were verified empty after the tests.

## Database posture verified on development

- 37/37 public tables have Row Level Security enabled.
- 32 organization-scope columns are `NOT NULL`.
- 59 organization-aware composite foreign keys are present.
- Supabase Security Advisor: zero findings.
- Supabase Health Advisor: zero findings.
- The commercial migration-safety workflow's static scan passed for all 13 critical control-plane/security migrations: each is transaction-wrapped and none contains the prohibited destructive statements checked by the workflow.
- Public views use invoker security; financial RPC implementations are held in the non-public `private` schema.
- Direct DML on ledger tables is restricted to tenant-guarded RPCs; master-data updates use column-level grants.

## Scenarios executed

All tests below passed against the development database using temporary users and organizations. Fixtures were rolled back.

1. **Onboarding**
   - Verified-email signup creates an owner membership and a 14-day trial.
   - Unverified-email signup is rejected.
   - A second active owned organization for the same account is rejected.

2. **Invitations**
   - Organization owner creates an accountant invitation.
   - Invitee can see and accept the invitation.
   - The resulting accountant membership is active.

3. **Tenant isolation and profile privacy**
   - Owners and viewers see only their own organization’s financial rows.
   - Cross-tenant financial reads return no rows.
   - Viewer direct writes are blocked.
   - A user can read their own profile, not another user’s profile.

4. **Accounting and idempotency**
   - Capital: EGP 50,000.
   - Revenue: EGP 120,000.
   - Expenses: EGP 40,000.
   - Net project profit: EGP 80,000.
   - Six journal lines balance: total debit equals total credit at EGP 210,000.
   - Cash balance: EGP 80,000; project capital balance: EGP 50,000; investor capital account: EGP 50,000.
   - Repeating the same request ID reuses the original transaction; changing the payload for that request ID is rejected.

5. **Investor settlement and closure**
   - Parent share is calculated only on the investor’s EGP 80,000 profit: EGP 8,000.
   - Investor net profit entitlement: EGP 72,000.
   - Settlement preparation and approval create accruals, not payouts.
   - Parent payout is rejected before project closure.
   - Investor EGP 72,000 is paid after approval; the project is reconciled and closed; parent EGP 8,000 is paid only after closure.
   - Final cash and project-capital balances are zero.

6. **Subscription enforcement**
   - Active subscription: financial access allowed.
   - Expired trial: financial reads and writes blocked.
   - Past due within seven days: access allowed during grace period.
   - Past due beyond seven days: financial access blocked.
   - Suspended organization: financial access blocked.
   - Organization and subscription metadata remain visible to members so the owner can review renewal status.

7. **Role separation**
   - Accountant can create zero-opening-balance accounts and correct posted transactions.
   - Accountant cannot post a non-zero opening balance; owner approval is required.
   - Operator can record transactions but cannot create accounts, edit accounts, or edit posted transactions.
   - Viewer remains read-only at the database boundary.
   - Platform support can inspect organization/subscription metadata but cannot read customer financial rows or change subscriptions.

## Release gates still open

- **Production migration history is not reconciled:** production has 63 applied versions, development has 43, and 13 production-applied versions have no matching SQL file in either repository branch. Their original SQL bodies were not found in current GitHub path history. Do not guess or create placeholder migrations. Recover the authoritative SQL and rehearse the migration-ledger/schema reconciliation on a restored copy before any production rollout. Details: [MIGRATION_HISTORY_RECONCILIATION.md](MIGRATION_HISTORY_RECONCILIATION.md). The repository is also not yet a complete clean-project bootstrap.

- **Frontend build not verified:** the latest GitHub Actions run ended in `startup_failure` before jobs started. The latest Vercel status explicitly reports deployment rate limiting with a 24-hour retry window. No successful frontend build has been observed.
- Browser-based end-to-end testing is still required after a successful build.
- Dashboard role labeling was corrected to display the actual organization role (owner/accountant/operator/viewer), rather than labeling every non-owner as an operator.
- Date-only form defaults now use the device's local calendar date instead of slicing a UTC timestamp, preventing date fields (including agreement, reservation, sale, cost, closure, and report dates) from shifting to the previous day in UTC-positive time zones.
- Paid plan names, limits, and EGP pricing have not been finalized.
- Payment collection, renewal, refunds, and automated billing-provider webhooks are not implemented; the platform dashboard remains read-only.
- Invitation email delivery is not integrated; invitation creation/acceptance logic is database-tested.
- Platform Owner account provisioning remains an explicit out-of-band step.
- Local/offline distribution and full English localization are not complete.

## Release rule

Keep PR #1 in draft. Do not merge it, apply its tenant migrations to production, or deploy the commercial portal to production until the release gates above are resolved and production migration reconciliation is separately reviewed.
