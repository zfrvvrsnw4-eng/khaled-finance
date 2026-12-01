# Mizan Doc — Production RPC Port Inventory (2026-12-01)

Status: READ-ONLY catalog comparison and release planning
Production project: vfjplrmaduoxhgpcwtsr
Development project: buvaukrdvsxvfynwyoku
No Production DDL/DML was executed.

## Production authenticated-callable SECURITY DEFINER inventory

The current Production catalog exposes the following 14 public SECURITY DEFINER signatures to authenticated:

1. approve_project_settlement(p_settlement_id uuid)
2. cancel_transaction(p_transaction_id uuid, p_reason text)
3. close_project_after_reconciliation(p_project_id uuid, p_final_settlement_id uuid, p_closing_date date, p_notes text)
4. create_account_with_opening_balance(p_account_name text, p_account_type text, p_project_id uuid, p_owner_person_id uuid, p_currency text, p_opening_amount numeric, p_account_category text)
5. current_user_role()
6. edit_transaction(p_transaction_id uuid, p_transaction_type text, p_amount numeric, p_transaction_date timestamptz, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_reason text, p_request_id uuid)
7. prepare_project_settlement_v2(p_settlement_id uuid)
8. record_and_post_transaction(p_transaction_type text, p_amount numeric, p_transaction_date timestamptz, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_request_id uuid)
9. record_investor_settlement_payment(p_allocation_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamptz, p_reference_number text, p_notes text, p_request_id uuid)
10. record_project_owner_closure_payment(p_closure_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamptz, p_reference_number text, p_notes text, p_request_id uuid)
11. record_unit_reservation_deposit(p_reservation_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamptz, p_notes text, p_request_id uuid)
12. record_unit_reservation_deposit_refund(p_deposit_id uuid, p_account_id uuid, p_amount numeric, p_refund_date timestamptz, p_notes text, p_request_id uuid)
13. reverse_investor_settlement_payment(p_payment_id uuid, p_reason text)
14. reverse_project_owner_closure_payment(p_payment_id uuid, p_reason text)

All 14 inspected Production functions have explicit search_path configuration, but that alone does not provide tenant isolation. Their legacy implementations call public.current_user_role(), which in Production resolves a global role from user_profiles and is not organization-scoped.

## Development tenant-aware implementation pattern

Catalog inspection confirms Development contains:
- SECURITY DEFINER implementations in the non-exposed private schema for the 13 business RPCs above (excluding the public role wrapper itself).
- SECURITY INVOKER public wrappers retaining the same frontend-facing RPC names/signatures.
- A SECURITY DEFINER private.current_user_role() resolver that reads the active organization from private.current_organization_id(), then maps active organization_members roles to the compatibility role names owner/accountant/operator.
- A SECURITY INVOKER public.current_user_role() wrapper that delegates to the private resolver.
- Tenant record guards (private.require_financial_record_org) in each of the 13 private business implementations inspected.
- The 8-argument legacy record_and_post_transaction overload is not executable by authenticated; the 9-argument p_request_id overload is executable and is the supported frontend path.

The grep-level catalog audit found the tenant record guard in all 13 private business implementation bodies. A guard's presence is not a complete proof: each implementation still requires body-level review of every referenced record ID and every parent/child relationship, plus negative cross-tenant tests.

## Porting rules

1. Do not replay Development migration history against Production. The histories do not overlap and Production is a different legacy schema.
2. Do not simply rename/move Production functions into private or install wrappers around their unchanged bodies. Prior comparison showed Production public bodies and Development private bodies are not byte-identical.
3. Port each Production business function deliberately into private, retaining its exact frontend-facing public signature and preserving business rules, journal postings, locking, idempotency, error semantics, and audit writes.
4. Public wrappers must be SECURITY INVOKER and call only the intended private implementation. Verify EXECUTE grants on both wrapper and implementation. Do not grant authenticated direct access to private implementation functions unless specifically required and reviewed.
5. Preserve the 9-argument idempotent transaction RPC and keep the 8-argument overload unavailable to authenticated.
6. Role authorization must resolve against the selected active organization and subscription entitlement. Do not trust the legacy global user_profiles.role as a tenant boundary.
7. For each RPC, enumerate all UUID inputs and rows loaded/updated/inserted; prove each row belongs to the active organization before use. Check linked accounts, projects, people, settlements, allocations, receipts, journal entries, transactions, closures, and reversal rows as applicable.
8. Confirm that trigger functions called from SECURITY DEFINER RPCs cannot cross tenant boundaries and that all trigger-assigned organization_id values agree with parent records.
9. Run restored-clone tests for owner/operator/accountant permissions, inactive membership, expired subscription, past_due grace, cross-organization IDs, duplicate request IDs, replay, concurrent calls, journal balance, and rollback on any failed sub-operation.

## Function-specific review checklist

| Function | Main record scope to prove |
|---|---|
| approve_project_settlement | settlement, project, allocations, loss ledger rows, loss recovery links, accounts, journal entry/lines |
| cancel_transaction | transaction, linked settlement/closure payment exclusions, original and reversal journal entries, audit row |
| close_project_after_reconciliation | project, final settlement, units/sales/receipts, agreements, transactions, capital/profit/loss balances, closure, journal |
| create_account_with_opening_balance | optional project, owner person, account, opening journal |
| edit_transaction | transaction, old/new project/person/accounts, linked journal and reversal, audit row |
| prepare_project_settlement_v2 | settlement, project, agreements, people, transactions, prior loss ledger and recovery links, allocations and snapshots |
| record_and_post_transaction (9 args) | optional project/person, source/destination accounts, transaction, journal entry/lines, request_id |
| record_investor_settlement_payment | allocation, settlement, project, cash account, transaction, journal, payment, audit |
| record_project_owner_closure_payment | closure, project, account, payable/distribution accounts, transaction, journal, payment, audit |
| record_unit_reservation_deposit | reservation, unit, cash account, liability account, transaction, journal, deposit |
| record_unit_reservation_deposit_refund | deposit, reservation, unit, cash/liability accounts, transaction, journal, refund |
| reverse_investor_settlement_payment | payment, allocation, settlement, transaction, journal reversal, audit |
| reverse_project_owner_closure_payment | closure payment, closure, transaction, journal reversal, audit |

## Current gate

This inventory is not a Production migration and does not claim that the RPC port is complete. The RPC body-level port, trigger behavior reconciliation, backup/restore rehearsal, and restored-clone cross-tenant test suite remain mandatory before Production cutover.
