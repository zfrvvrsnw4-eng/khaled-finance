# Mizan Doc — Production Security Readiness Update
Date: 2026-12-01
Branch: commercial-v2
Environment reviewed: Production Supabase project vfjplrmaduoxhgpcwtsr (read-only review)

## User-verified application roles
The product owner reports that manual tests for the owner, accountant, and operator roles are complete and working as expected. This is accepted as a user-verified application workflow result. It does not replace cross-tenant authorization tests or database security review.

## Live Supabase security checks
- Production security checks completed with no Critical findings.
- Production Warning findings:
  - Leaked Password Protection is disabled.
  - 14 SECURITY DEFINER functions are executable by authenticated users.
- Development security checks completed with no Critical findings.
- Development Warning finding:
  - Leaked Password Protection is disabled.

## Confirmed Production multi-tenant blocker
A read-only catalog query confirmed:
- There are currently zero columns named organization_id in the Production public schema.
- All 14 authenticated-callable SECURITY DEFINER functions reviewed use public.current_user_role().
- None of those 14 function definitions contains an organization_id or org_id scope check.

Affected functions:
1. approve_project_settlement(uuid)
2. cancel_transaction(uuid, text)
3. close_project_after_reconciliation(uuid, uuid, date, text)
4. create_account_with_opening_balance(text, text, uuid, uuid, text, numeric, text)
5. current_user_role()
6. edit_transaction(uuid, text, numeric, timestamptz, text, uuid, uuid, uuid, uuid, text, uuid)
7. prepare_project_settlement_v2(uuid)
8. record_and_post_transaction(text, numeric, timestamptz, text, uuid, uuid, uuid, uuid, uuid)
9. record_investor_settlement_payment(uuid, uuid, numeric, timestamptz, text, text, uuid)
10. record_project_owner_closure_payment(uuid, uuid, numeric, timestamptz, text, text, uuid)
11. record_unit_reservation_deposit(uuid, uuid, numeric, timestamptz, text, uuid)
12. record_unit_reservation_deposit_refund(uuid, uuid, numeric, timestamptz, text, uuid)
13. reverse_investor_settlement_payment(uuid, text)
14. reverse_project_owner_closure_payment(uuid, text)

The fact that these functions are executable by authenticated users is not, by itself, proof of a vulnerability: the frontend relies on authenticated RPC calls. The blocker is the absence of organization-scoped ownership checks in a multi-tenant SaaS production schema. Do not revoke EXECUTE blindly; that would break legitimate app workflows without fixing the underlying data model.

## Release safety rules
- No Production DDL/DML has been run as part of this review.
- Do not merge or push Development migrations wholesale into Production.
- Do not alter the Production owner/operator identities or user_profiles.
- Do not grant platform_admin.
- Do not connect mizandoc.site or enable live Paymob checkout until security and release gates are passed.
- Keep Paymob disabled / "قريبًا" pending a successful end-to-end payment test.

## Required next engineering work
1. Prepare a true Production clone/restore in a separate isolated environment; a Supabase development branch is not a copy of Production data.
2. Design and rehearse organization_id rollout and backfill for every tenant-owned financial and real-estate table.
3. Replace global role resolution with organization-aware membership/role checks.
4. Add a shared financial-record organization guard and enforce it in each SECURITY DEFINER function and relevant trigger.
5. Review SECURITY DEFINER triggers, including reservation conversion and installment allocation.
6. Run two-organization UUID-substitution tests for reads, writes, RPCs, reports, unit reservations, contracts, receipts, refunds, and settlements.
7. Re-run owner/accountant/operator workflows and accounting invariants (balanced posted journals, idempotency, reversals, and audit logs) on the isolated rehearsal database.
8. Enable leaked-password protection after checking its effect on password creation/reset flows.
9. Complete backup/restore rehearsal before any Production migration.

## Product scope reminder
Mizan Doc remains a financial/accounting platform for projects, investments, and real-estate operations. General trade inventory, procurement, and commercial stock workflows remain retired. Real-estate units, reservations, contracts/sales, receipts, installments, refunds, project costs, and financial reporting remain in scope.
