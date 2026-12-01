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


## Continuation update — pilot and domain verification (2026-12-01 19:50 UTC)

This section supersedes conflicting earlier deployment, tenant-schema, and release-status statements above.

### Live site and custom domains
- Production site: https://mizandoc.site
- Alternate hostname: https://www.mizandoc.site
- Both hostnames are attached to the Cloudflare Pages project `khaled-finance` and report `status=active`, with domain verification and HTTP validation active.
- DNS records are CNAMEs to `khaled-finance.pages.dev` and are currently DNS-only.
- Cloudflare Browser Rendering loaded the root hostname successfully and returned HTTP 200 with the Mizan Doc signup landing page.
- Mobile layout probe at 390px reported document and body widths of 390px, with Arabic RTL rendering and no horizontal overflow.
- Cloudflare Pages production branch is `main`; production build and deployment stages were successful for the current pre-documentation commit. A documentation-only commit will trigger a fresh build/deploy.

### Current Production tenant schema and organization
- Production has 46 public base tables. Four retired general-stock tables intentionally remain absent: `commercial_product_categories`, `commercial_products`, `commercial_stock_movements`, and `commercial_warehouses`.
- All 487 columns across the 46 in-scope Production public tables match the corresponding Development columns by table/column presence, type, and nullability. The four retired general-stock tables (43 Development columns) are intentionally absent from Production.
- All 399 Development constraints for in-scope public tables exist in Production. Production additionally has 34 organization-scoped unique constraints used by tenant composite foreign keys.
- Production has 41 tenant-scoped public tables with an `organization_id` column; all 41 have RLS enabled.
- Current Production has one active organization, **Mizan Doc**, with two active members (organization owner and operator), one organization settings row, and one active 14-day trial subscription. The trial limits are 2 users and 3 projects.
- Current customer financial/real-estate tables are empty (no accounts, projects, people, agreements, transactions, journal entries/lines, units, or sales). The two Auth identities, organization, membership, settings, and trial subscription remain. This is compatible with the owner's instruction that prior accounting/project rows were disposable test data and may be recreated.
- All rows in the 41 tenant-scoped tables currently have non-null organization scope; the null-organization count is zero.

### Fresh tenant-isolation smoke test
- In a single rollback-only SQL transaction, the existing operator identity invoked the same `create_customer_organization` onboarding RPC used by the app to create a temporary second organization and 14-day trial.
- With the temporary organization selected in the request header, authenticated RLS reads returned zero projects, accounts, transactions, and journal entries belonging to the existing Mizan Doc organization.
- The test also confirmed that only the temporary organization's membership and subscription were visible in that tenant context.
- The transaction was rolled back; a follow-up query confirmed that no temporary organization remained.
- This is a database/RLS smoke test, not a complete authenticated browser E2E or adversarial role-matrix test.

### Remaining pilot gates
1. Set Supabase Auth Site URL to `https://mizandoc.site` and allow redirects for both `https://mizandoc.site/**` and `https://www.mizandoc.site/**`; verify signup confirmation and password-reset links on the custom domain.
2. Configure and verify a production SMTP sender for Auth emails and invitation delivery. Invitation RPCs are database-backed, but email delivery has not been verified.
3. Resolve the Supabase Auth leaked-password protection warning. Current Security Advisor still reports it disabled.
4. Paid plans are configured at Starter EGP 999/month, Professional EGP 1,999/month, and Business EGP 2,999/month (with yearly variants) but remain inactive pending commercial approval. Only the 14-day trial is active.
5. Paymob is not ready: Production has no deployed Edge Functions, no verified Paymob sandbox round-trip, and no live credentials. Keep paid checkout disabled.
6. Complete authenticated browser E2E on desktop and mobile for signup, email confirmation, login, reset, organization onboarding, roles/invitations, accounts, transactions, posted journals, reports, project/real-estate lifecycle, settlements, and reversals.
7. Complete a negative role matrix and cross-tenant UUID-substitution checks for every write RPC and sensitive read/report.
8. Update this document after the fresh documentation-triggered build/deploy is verified.

**Pilot recommendation:** do not enter either real company until gates 1–3 and the core finance/tenant E2E tests are complete. Once cleared, onboard the two companies as separate organizations with separate owner accounts and validate their data isolation before loading operational balances.


### Additional rollback-only role and accounting workflow tests
- **Owner accounting workflow:** created a temporary project and revenue/cash/expense/bank accounts; posted EGP 100 income, EGP 40 expense, and EGP 20 cash-to-bank transfer. The income retry with the same request UUID returned the same transaction ID. The two project transactions produced two posted journals and four journal lines; project debits and credits both equaled EGP 140. Cash balance reconciled to EGP 40 and bank balance to EGP 20 after the transfer.
- **Operator permissions:** the operator successfully recorded an EGP 75 income transaction and its posted journal. Direct account creation through the account RPC was denied (P0001), matching the intended owner/accountant-only account administration rule.
- **Viewer permissions:** after temporarily changing the operator membership to viewer inside a rollback-only transaction, a direct financial transaction RPC was denied (42501) and created zero transactions. The rollback restored the original operator role.
- Every project, account, transaction, journal, membership-role change, and test request ID from these tests was inside a transaction that was rolled back. Follow-up Production counts remain zero for customer financial/real-estate tables.
- Cloudflare Browser Rendering returned HTTP 200 and the Mizan Doc signup page on both custom hostnames. The root domain's 390px mobile probe showed 390px document/body width and RTL layout; the www hostname also rendered the signup form successfully.
- GitHub Actions build passed for commit `15a1fafc6ae85312211db63d2d186959165d21d3`; the matching Cloudflare Pages production deployment completed queued, initialize, clone, build, and deploy stages successfully.

### Updated release decision
- The domain is connected and the Production build is green.
- Database-level onboarding, tenant isolation, owner accounting, operator transaction entry, and viewer write denial have passed rollback-only smoke tests.
- This does **not** replace authenticated browser E2E tests or full project settlement/closure and real-estate lifecycle acceptance tests.
- Keep the two real-company pilot on hold until Supabase Auth custom-domain redirect settings and reliable Auth/invitation email delivery are configured and verified. The leaked-password protection warning remains open; paid plans and Paymob remain disabled.
