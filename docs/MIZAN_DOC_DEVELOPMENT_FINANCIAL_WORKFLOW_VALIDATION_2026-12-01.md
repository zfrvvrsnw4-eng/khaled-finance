# Mizan Doc — Development Financial Workflow Validation (2026-12-01)

Environment: Development Supabase project `buvaukrdvsxvfynwyoku`  
Git branch reviewed: `commercial-v2`  
Production: untouched.  
Data handling: every fixture used by the validation scripts was wrapped in a transaction and rolled back.

## Completed in this validation pass

### Settlement allocation and loss recovery
Executed `supabase/tests/owner_capital_settlement_distribution_manual.sql` successfully.

Validated:
- Actual investor capital is calculated from posted investment/withdrawal transactions at the settlement cutoff.
- Owner capital participation is separated from investor capital participation.
- Developer profit share is calculated only from investor profit after recovery of prior losses.
- Developer allocation does not absorb project losses.
- Investor and owner losses carry forward and recover from their own future profit shares.
- Owner-only projects can be settled without creating empty investor allocations.
- Approved owner capital snapshots are immutable to direct authenticated updates.

### Closure entitlements and payout reversal
Executed `supabase/tests/owner_capital_closure_entitlements_manual.sql` successfully.

Validated:
- Developer entitlement and owner-capital profit entitlement remain separate.
- Closure payout replay with the same request ID and same payload returns the original payment.
- Reusing the same request ID with a different payload is rejected.
- Reversing owner-capital profit payout restores the payable and allows a new payout.
- Cash and owner-capital ledgers reconcile.
- Direct authenticated mutation of finalized payout rows is denied.

### Owner capital ledger and investor validation
Executed successfully:
- `supabase/tests/project_owner_capital_ledger_manual.sql`
- `supabase/tests/owner_capital_investor_validation_manual.sql`

### Tenant-aware transaction RPC authorization
Executed `supabase/tests/tenant_financial_rpc_authorization_manual.sql` successfully. All six assertions passed:
- Cross-tenant financial RPC request rejected.
- Duplicate request posts once.
- Duplicate request reuses the same transaction.
- Idempotent overload available.
- Legacy non-idempotent overload denied.
- Valid transfer posts balanced journal entries.

### Atomic end-to-end project closure
Executed an additional Development-only transactional fixture test against `public.close_project_with_automatic_payouts`. The test passed and rolled back all fixture rows.

Validated in one database transaction:
- Final approved settlement is required.
- Investor principal is returned.
- Owner principal is returned through the owner-capital ledger.
- Outstanding investor profit is paid.
- Developer profit entitlement is paid.
- Owner-capital profit entitlement is paid separately.
- Project-funds balance reconciles to zero.
- Project is marked completed only after the full workflow succeeds.
- Replaying the same closure request returns the same closure and does not create a duplicate closure.

One initial assertion in the ad-hoc test incorrectly expected owner-capital principal return to appear as a generic transaction withdrawal. The implementation records that movement in `project_owner_capital_movements`; the assertion was corrected, and the complete test then passed. Both test runs were rolled back.

## Security hardening in this pass

Revoked direct `EXECUTE` from `authenticated` on:

`private.financial_record_organization_id(text, uuid)`

Post-change verification:
- `authenticated`: cannot execute the helper directly.
- `postgres`: retains execution.
- The settlement, closure, and tenant RPC tests above passed after the change.

No blanket schema privileges or RLS policies were changed.

## Advisor snapshot

- Security: one warning remains — Supabase leaked-password protection is disabled.
- Performance: 94 unused-index informational findings. No index was removed; usage statistics in a development environment are not sufficient evidence for destructive index cleanup.
- Health: no findings.

## Remaining release gates

- Product owner confirmed in the Supabase Dashboard that `private` is NOT listed under Data API Exposed schemas. This closes the API-exposure check for Development. Database grants remain: `authenticated` has `USAGE` on `private` and execute privilege on 50 of 59 SECURITY DEFINER routines; `anon` has no `USAGE` and no executable routines. Because the schema is not exposed through Data API, these grants do not make private RPC endpoints available through PostgREST. Continue reviewing the internal grant surface and callers; do not revoke privileges blindly because public wrappers and trigger functions may rely on private routines.
- Leaked-password protection cannot be enabled on the current Free Supabase organization plan; Supabase documents this feature as Pro-and-above. The warning is a known residual risk until the plan is upgraded. The sign-in UI now handles a compromised-password signal if Supabase returns one and warns the signed-in user; this does not replace server-side leaked-password protection.
- The product owner confirmed the desktop/mobile UI review has been completed with no reported issues. CI frontend build and production build both passed for the latest branch head.
- Latest Cloudflare Preview deployment succeeded for commit `2e7169b19dba17e1c8e375c4a81785ea740ef194`: `https://9cec06fd.khaled-finance.pages.dev`. Deployment environment is `preview`, branch is `commercial-v2`, and its configured Supabase project ref is the Development project `buvaukrdvsxvfynwyoku`.
- Latest observed Production deployment remains on branch `main` at commit `85517da250e67a6287f62a95592e5d3a3f174720`; no Production deployment or DDL/DML was performed in this pass.
- Keep Production migration planning separate: Production schema and tenant architecture differ materially from Development.

No Production DDL/DML, Production deployment, or custom-domain change was performed.

## 2026-12-01 — Private helper privilege minimization
- Confirmed `private` is not in Data API Exposed schemas (user checked Dashboard).
- Dependency review found public SECURITY INVOKER RPC wrappers call private SECURITY DEFINER entrypoints, so blanket EXECUTE revocation would break live RPCs.
- Added and applied Development migrations `20261201162144_revoke_unneeded_private_helper_execute` and `20261201162511_restore_private_helpers_used_by_rls_policies`.
- Revoked authenticated EXECUTE on 11 private helpers that are not direct public RPC entrypoints, policy expressions, or public view dependencies: trigger organization assignment helper; current organization / membership / email resolvers; membership and financial-role helpers; platform admin/owner predicates; and current-organization requirement helper.
- Kept private schema USAGE and required EXECUTE on public-wrapper entrypoints. The migration contains assertions that critical transaction, unit receipt, and project closeout entrypoints remain executable.
- A first test correctly exposed that several helpers are called directly by RLS policies. The initial authenticated project-insert smoke test failed with `permission denied for function current_organization_id`; the transaction did not persist. Added correction migration `20261201162511_restore_private_helpers_used_by_rls_policies`, restoring grants for eight helpers referenced by policies. Kept only three helpers revoked: `assign_financial_organization_id` (trigger entrypoint, SECURITY DEFINER), `current_organization_membership_role`, and `require_current_organization` (used internally by SECURITY DEFINER implementations). Re-ran the authenticated project-insert smoke test successfully; the test transaction was rolled back. Final catalog check: 59 private SECURITY DEFINER functions total; authenticated can execute 47; anon can execute 0.
- Scope: Development only. No Production changes.