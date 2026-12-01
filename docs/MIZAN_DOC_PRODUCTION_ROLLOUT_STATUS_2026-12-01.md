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


## Final continuation update — production cutover and workflow verification (2026-12-01 19:58 UTC)

This addendum supersedes earlier statements in this document that Production had not been changed, that customer tables still contained legacy test rows, or that no Production Edge Functions were deployed.

### Current live deployment
- Cloudflare Pages project: `khaled-finance`, production branch `main`.
- Active hostnames: `https://mizandoc.site`, `https://www.mizandoc.site`, and `https://khaled-finance.pages.dev`.
- Production Pages environment is configured for Supabase project `vfjplrmaduoxhgpcwtsr`; Preview remains isolated on Development project `buvaukrdvsxvfynwyoku`.
- The latest documentation-only deployment was queued at the time of this update; the previously verified production deployment remains live while that build completes.

### Final Production database state
- 46 public base tables are present; the four general-stock/inventory tables remain intentionally absent.
- 41 public tables contain `organization_id`; all 41 have RLS enabled and zero rows with a null organization ID.
- In-scope table/column presence, data types, and nullability match Development. In-scope constraints and index definitions were reconciled; the missing owner-capital snapshot settlement uniqueness constraint was added.
- Production RLS policies were aligned with the validated Development policy set. Legacy broad write grants on accounts, agreements, projects, units, reservations, and receipts were removed; only approved column-level edits and RPC-backed ledger writes remain.
- One active organization (Mizan Doc), two active members (organization owner and operator), two confirmed Auth identities, one active 14-day trial, and one organization-settings row remain.
- Trial limits: 2 users and 3 projects. Trial features include accounting, projects, audit log, investments, real estate, reports, and team management. Paid plans remain inactive pending commercial approval.
- `platform_admins` currently contains zero rows. No tenant user has been promoted to platform-owner/platform-admin privileges.

### Rollback-only Production smoke tests completed
All created records were inside explicit transactions that were rolled back. Final business-table counts remain zero.

- Owner and operator authenticated-context checks: correct organization role resolution, active subscription access, and tenant-scoped reads.
- Cross-tenant RLS check: a temporary second organization/member was created; the first organization's owner could not select the second organization or its membership, and the invalid organization header resolved to null. The transaction was rolled back.
- Accounting workflow: temporary real-estate/other projects and cash/revenue/expense accounts; income transaction posting; exactly two balanced journal lines; same request UUID replay returned the same transaction; mismatched payload replay was rejected; direct transaction-table insert was denied.
- Edit/cancel workflow: transaction edit created a superseding replacement, cancellation succeeded, and both actions were recorded in the transaction audit trail.
- Real-estate workflow: unit and reservation creation, reservation deposit posting, sale-to-reservation link, installment schedule, sale receipt allocation, and receipt refund/reversal all completed successfully.
- Invitation RPC: database invitation creation succeeded when the plan limit was temporarily raised inside a rollback-only test. Under the live trial limit of two users, a third member invitation is correctly blocked.
- These are database/RLS smoke tests. They do not replace authenticated browser E2E or a complete adversarial write-RPC UUID-substitution matrix.

### Edge Functions and external services
- Production Edge Functions are now deployed and ACTIVE: `send-organization-invitation`, `create-paymob-checkout`, and `paymob-webhook`.
- The frontend still shares invitations manually and does not invoke the invitation-email function.
- Invitation email delivery is not verified; the function requires a configured mail provider (including `RESEND_API_KEY` and `INVITATION_FROM_EMAIL`).
- The Paymob checkout button remains disabled and paid plans remain inactive. No sandbox payment round-trip or live Paymob credentials were verified. Keep payment collection and live mode disabled.
- Auth SMTP delivery, custom-domain Site URL/redirect allow-list, and password-reset/signup confirmation flows still require dashboard verification.

### Security and release gates
- Supabase Security Advisor currently reports one warning: leaked-password protection is disabled. Performance Advisor reports unused indexes in the intentionally empty business database; do not remove indexes without representative workload data.
- No public `SECURITY DEFINER` function is executable by `anon` or `authenticated`; the Paymob payment processor is service-role-only. Trigger-only functions are not directly executable by client roles.
- Do not run `supabase db push`, migration repair, or bulk replay of Development history against Production. Migration histories remain divergent; continue with reviewed forward-only Production changes only.
- Public commercial launch remains conditional on Auth email/redirect configuration, leaked-password protection, authenticated browser E2E, pricing approval, and a deliberate decision about platform-owner access.


### Real-estate sale/refund regression and service-role correction
- Production and Development were missing full trusted-backend CRUD/execute grants on objects created by the `postgres` migration role. Restored `service_role` privileges on existing public tables, sequences, and public functions, and restored matching default privileges for future public objects. No privileges were added to `anon` or `authenticated`; the service-role key is not present in Cloudflare frontend environment variables.
- Verified service-role table grants now match Development for every in-scope Production object (the 35-grant difference is exactly five retired stock tables absent from Production). All 69 in-scope Production public functions are executable by `service_role`; no public function is executable by `anon`.
- Found a real accounting defect in `unit_installment_balances`: a refunded sale receipt remained in `unit_installment_allocations` and was still counted as paid. Before the fix, a fully refunded EGP 200 receipt left EGP 200 marked paid and EGP 800 remaining on a EGP 1,000 sale.
- Added and applied `20261201190002_fix_unit_installment_balances_after_refunds.sql` to both Development and Production. The view now counts allocations only when their linked receipt is still `completed`, scopes joins by organization, and remains `security_invoker=true`.
- Re-ran the exact rollback-only refund regression: after receipt status became `reversed`, paid installments correctly returned to EGP 0 and remaining installments to EGP 1,000. The allocation history is retained for audit.
- Added `supabase/tests/unit_installment_refund_balance_manual.sql` as a rollback-only regression test.

### Full real-estate lifecycle smoke test (Production, rollback-only)
- Created a temporary real-estate project, unit, buyer reservation, cash account, reservation-liability account, and revenue account.
- Recorded an EGP 100 reservation deposit, converted the matching reservation into an EGP 1,000 sale, generated two installments, recorded an EGP 200 sale receipt, refunded that receipt, cancelled the sale, and refunded the original EGP 100 reservation deposit.
- Verified the sale ended cancelled, the reservation returned to active, the unit returned to reserved, the sale receipt was reversed, and one sale refund, one sale cancellation, one deposit refund, and one deposit-application reversal were recorded.
- Verified installment paid/remaining values after the EGP 200 receipt refund were EGP 100 / EGP 800 (the original EGP 100 deposit remained applied until sale cancellation), and final cash and reservation-liability balances both returned to EGP 0.
- Project-linked posted journal debits and credits both totalled EGP 500. All temporary records were rolled back.


### Required Supabase Dashboard setup before the two-company pilot
These Auth settings are not exposed by the connected database/project actions and must be configured in Supabase Dashboard:

1. **Authentication → URL Configuration**
   - Site URL: `https://mizandoc.site`
   - Redirect URLs: `https://mizandoc.site/**`, `https://www.mizandoc.site/**`, `https://*.khaled-finance.pages.dev/**`, and `http://localhost:5173/**`.
2. **Authentication → SMTP Settings**
   - Configure a verified transactional email sender using the Mizan Doc domain.
   - Send and verify signup confirmation and password-reset emails.
   - Organization invitations are currently created in-app and shared manually using the copyable invitation details (for example, via WhatsApp); automatic invitation email is not implemented.
   - Do not paste SMTP passwords or API secrets into chat; enter them only in the Supabase Dashboard/provider.
3. **Authentication → Password Security**
   - Enable leaked-password protection if supported by the selected Supabase plan. The current Security Advisor warning remains until enabled.

After these settings are complete, perform one end-to-end signup/confirmation/password-reset cycle on the custom domain before inviting the two pilot companies.


### Final role and reporting-view isolation checks
- The corrected control-plane RLS manual test passed all 20 assertions in Production, including owner-only organization changes, support restrictions, unverified-email blocking, and denial of direct accountant membership administration.
- An accountant successfully created an account through the approved RPC; an operator was denied direct account creation; an operator could post an income transaction; and a viewer was denied the same financial write RPC.
- With source project/unit/sale rows present in Organization A and the authenticated request switched to Organization B, all five reporting views returned zero matching rows: `project_real_estate_financial_summary`, `project_unit_sales_summary`, `unit_customer_statement_events`, `unit_customer_statement`, and `unit_installment_balances`.
- The view checks ran as `authenticated` (not as the database owner), so underlying tenant RLS was actually exercised. The source rows and temporary second organization were rolled back.


### Migration-ledger warning (do not bulk-push)
- Current Development and Production schema fingerprints/tenant columns/constraints have been compared and the in-scope schemas now match, but their Supabase migration ledgers are still divergent: Development has 143 applied version IDs and Production has 199, with no shared version IDs.
- Some Production changes were applied as reviewed forward-only migrations against the pre-existing legacy database, and the Supabase migration tool generated execution-time version IDs. The repository migration filenames therefore do not constitute an exact replayable history for either existing project.
- **Do not run `supabase db push`, bulk migration replay, or migration repair against either existing project.** Future schema changes must be reviewed and applied forward-only until a formal baseline/ledger reconciliation is designed and rehearsed.
- No database reset was performed. Production's two Auth users, one organization, two memberships, and one trial subscription remain; financial and real-estate records are empty as requested.
