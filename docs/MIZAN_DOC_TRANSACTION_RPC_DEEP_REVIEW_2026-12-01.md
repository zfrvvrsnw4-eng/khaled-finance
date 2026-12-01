# Mizan Doc — Transaction RPC Deep Review (2026-12-01)

Status: READ-ONLY function-body comparison. No Production DDL/DML executed.

Projects:
- Production: vfjplrmaduoxhgpcwtsr
- Development: buvaukrdvsxvfynwyoku

## Function pair inspected

Production exposes:
- public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,uuid) — 9-argument idempotent entry point, SECURITY DEFINER.
- public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid) — legacy 8-argument posting implementation, SECURITY DEFINER.

Development uses:
- public 9-argument SECURITY INVOKER wrapper -> private 9-argument SECURITY DEFINER implementation.
- private 9-argument implementation performs organization checks for optional project/person and both account IDs, then performs request_id idempotency logic.
- The 9-argument private implementation calls the 8-argument public wrapper for the actual posting operation.
- The 8-argument public wrapper delegates to the private 8-argument SECURITY DEFINER implementation; authenticated users are not granted direct execution of the 8-argument path.

## Critical Production-specific findings

### A. The 9-argument Production entry point has no tenant guard

It checks login, then calls public.current_user_role() and accepts global owner/operator. It then:
- takes an advisory transaction lock keyed by request_id;
- looks up transactions by request_id without organization_id;
- returns an existing transaction if the supplied transaction fields match;
- otherwise calls the 8-argument public implementation and updates request_id.

The Production function does not check that project_id, person_id, from_account_id, or to_account_id belong to the caller's active organization before reading/using them. Its idempotency lookup is also global by request_id. This must not be exposed as-is in a multi-tenant service.

Development adds checks before idempotency lookup:
- project_id -> private.require_financial_record_org('projects', ...)
- person_id -> private.require_financial_record_org('people', ...)
- from_account_id -> private.require_financial_record_org('accounts', ...)
- to_account_id -> private.require_financial_record_org('accounts', ...)

### B. The legacy 8-argument posting implementation has no tenant guard in Production

The Production 8-argument function retains important business rules:
- allowed transaction types: income, expense, transfer, investment, withdrawal;
- positive amount, active project, active distinct accounts;
- currency equality and EGP-only enforcement;
- investor capital and project cash balance checks with locking;
- account type/project/person ownership checks by transaction type;
- balanced journal creation, posting, and atomic transaction creation.

But it relies on global current_user_role() and reads project/account/person/journal/transaction records by UUID without an organization ownership check. In a tenant migration this is a direct cross-organization risk unless the tenant guards and composite relationships are proven in the privileged function path.

### C. Required Production port

Do not patch only the 9-argument wrapper. The 9-argument implementation delegates to the 8-argument path, so both layers must be secured.

Required design:
1. Preserve the frontend-facing 9-argument public signature.
2. Convert public 9-argument function to SECURITY INVOKER wrapper calling private 9-argument SECURITY DEFINER implementation.
3. Private 9-argument implementation must:
   - require a valid authenticated user;
   - resolve exactly one active organization context;
   - require active financial membership and subscription entitlement;
   - authorize role owner/operator (or the explicitly approved role set);
   - verify organization ownership of project/person/source account/destination account before idempotency lookup;
   - scope request_id lookup and uniqueness to organization_id, or prove the globally unique request key cannot leak or collide across organizations;
   - preserve advisory locking and reject reuse of the same request_id with different payload;
   - call only the private 8-argument implementation.
4. Convert public 8-argument function to SECURITY INVOKER wrapper and keep it unavailable for authenticated callers unless specifically needed by a trusted internal path.
5. Port the 8-argument business implementation to private SECURITY DEFINER and add checks for every referenced row, including project/person/accounts and any balance rows or journal rows used to calculate available balances.
6. Keep balance locks and investor-capital advisory locks, and include organization identity in advisory-lock key material where appropriate.
7. Ensure INSERT triggers assign the active organization and reject any parent/child organization mismatch.
8. Verify transaction, journal_entry, and journal_line rows all receive the same organization_id and cannot reference accounts or transactions in another organization.
9. Preserve the accounting rules and Arabic error behavior unless an intentional product change is reviewed separately.

## Restored-clone test matrix

- Owner can post valid income, expense, transfer, investment, and withdrawal.
- Operator can post only the allowed transaction classes.
- Inactive organization membership is rejected.
- Expired subscription is rejected; past_due grace follows the defined seven-day rule.
- A project/person/account UUID from another organization is rejected before any transaction or journal row is created.
- A request_id reused with identical payload returns the same transaction only within the correct organization.
- A request_id reused with a different payload is rejected.
- Two organizations using the same client request UUID cannot read or receive each other's transaction.
- Concurrent identical requests create exactly one transaction and one posted journal entry.
- Concurrent withdrawals cannot overdraw investor capital or project funds.
- Every successful journal entry balances to zero and has exactly two expected lines for this transaction family.
- Any failure rolls back transaction, journal header, journal lines, and request ID atomically.
- Authenticated cannot call the 8-argument legacy overload directly.

## Current decision

Do not execute any Production SQL for this RPC until a full Production-specific port is authored, reviewed, and rehearsed against a restored clone. This file records a concrete release blocker and the acceptance tests; it is not a migration.
