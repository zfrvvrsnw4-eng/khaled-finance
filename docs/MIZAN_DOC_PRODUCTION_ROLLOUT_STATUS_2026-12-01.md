# Mizan Doc — Production rollout status

**Updated:** 2026-12-01  
**Repository:** `zfrvvrsnw4-eng/khaled-finance`  
**Production branch:** `main`  
**Production Supabase:** `vfjplrmaduoxhgpcwtsr`  
**Development Supabase:** `buvaukrdvsxvfynwyoku`

## What is now deployed

- Commercial v2 was merged into `main`; the latest verified production commit is `018a7b68db2bea9e8a4c971f2b58b2c715c4d1da`.
- GitHub Actions build completed successfully for that commit.
- Cloudflare Pages production deployment `77c6aa69-2f7c-4e81-b40d-cee3a404e910` completed successfully.
- Production URL: https://khaled-finance.pages.dev
- Production Pages environment points to the Production Supabase project. Preview points to the isolated Development project.
- The app is Arabic-first, mobile/PWA enabled, and has baseline security response headers.

## Production tenant foundation applied

- Organization **Mizan Doc** exists and is active.
- Existing customer roles are represented by two active memberships: `organization_owner` and `operator`.
- A 14-day trial subscription is active through **2026-12-15 18:58 UTC**.
- All 27 legacy financial and real-estate base tables now have `organization_id`.
- RLS is enabled on all 27 tables.
- 79 organization-aware composite foreign keys are present.
- All 27 tables have zero rows at the latest check; no financial test rows are required for the new tenant.
- The two global `user_profiles` identity records remain separate from tenant-owned financial data.
- Organization context is resolved from the `x-organization-id` request header and validated against active membership. Invalid/unmatched organization context resolves to null.

## Database verification performed

- Owner and operator RLS smoke tests each inserted and read a temporary customer/supplier row successfully; both tests were rolled back.
- A cross-tenant context smoke test inserted a temporary row under the valid organization, changed the request header to an unrelated organization UUID, and verified that the active organization became null and the row was invisible. The transaction was rolled back.
- Follow-up check confirmed zero leftover smoke-test rows.
- All 27 financial tables were checked for row counts; all are currently empty.
- Supabase Security Advisor: one warning remains — leaked-password protection is disabled.
- Supabase Health Advisor: no findings.
- Performance Advisor reports unused indexes in the currently empty database. Do not remove them until representative workload measurements exist.
- No public `SECURITY DEFINER` function was found executable by `anon` or `authenticated` in the latest catalog check.

## Subscription and billing state

- The trial plan is active with a limit of **2 users** and **3 projects**. The organization currently has two active members, so another invitation is correctly rejected by the current plan limit.
- Paid plans are configured but inactive. Pricing/activation is not enabled for public customers.
- Paymob checkout remains disabled; no live credentials or completed provider round-trip have been verified.
- Invitation creation/acceptance is database-backed, but invitation email delivery remains manual because no email provider is configured.

## Remaining release gates

1. Enable Supabase Auth leaked-password protection and verify email confirmation, password-reset templates, allowed redirect URLs, and abuse/rate-limit settings in the Auth dashboard.
2. Decide and approve commercial pricing, paid-tier activation, and the billing provider credentials before enabling payment collection.
3. Run a fresh authenticated browser E2E pass on desktop and mobile for signup/login, password reset, workspace onboarding, project/account creation, transactions, journal posting, reports, roles, invitations, and real-estate workflows.
4. Confirm the desired custom domain and connect it only after the E2E pass.
5. Reconcile the divergent Supabase migration histories before using any automated migration push. Production changes were applied as reviewed forward-only migrations with production-specific names; **do not run `supabase db push` or bulk-replay the Development migration history against Production**.
6. Keep general commercial stock/inventory outside the product scope; real-estate units, reservations, sales, receipts, installments, refunds, project costs, and financial reports remain in scope.

## Important operating note

The application is deployed and the production tenant/security foundation is in place, but this is **not yet a fully cleared public commercial launch**. The remaining gates above are real dependencies, not cosmetic checklist items.
