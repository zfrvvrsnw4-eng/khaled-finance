# Mizan Doc — Production RPC Security Gap
Date: 2026-12-01
Branch: `commercial-v2`
Status: **READ-ONLY FINDINGS — NO PRODUCTION CHANGES**

## Executive finding

A fresh catalog query against Production project `vfjplrmaduoxhgpcwtsr` found 14 functions in the exposed `public` schema that are both `SECURITY DEFINER` and executable by `authenticated`. All 14 use the legacy global role resolver `public.current_user_role()`. None contains `private.require_financial_record_org(...)` or an explicit `organization_id` check. The legacy resolver itself is SECURITY DEFINER and is based on global `user_profiles`, not an active organization membership.

This is a **multi-tenant launch blocker**. Do not expose Production to general SaaS tenants until the production-specific RPC port and its authorization tests are complete.

## Exact Production inventory (14)

| Function | Authenticated EXECUTE | Tenant guard in body | Legacy global role helper |
|---|---:|---:|---:|
| `approve_project_settlement(uuid)` | yes | no | yes |
| `cancel_transaction(uuid,text)` | yes | no | yes |
| `close_project_after_reconciliation(uuid,uuid,date,text)` | yes | no | yes |
| `create_account_with_opening_balance(text,text,uuid,uuid,text,numeric,text)` | yes | no | yes |
| `current_user_role()` | yes | n/a | legacy resolver |
| `edit_transaction(uuid,text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,text,uuid)` | yes | no | yes |
| `prepare_project_settlement_v2(uuid)` | yes | no | yes |
| `record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,uuid)` | yes | no | yes |
| `record_investor_settlement_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)` | yes | no | yes |
| `record_project_owner_closure_payment(uuid,uuid,numeric,timestamptz,text,text,uuid)` | yes | no | yes |
| `record_unit_reservation_deposit(uuid,uuid,numeric,timestamptz,text,uuid)` | yes | no | yes |
| `record_unit_reservation_deposit_refund(uuid,uuid,numeric,timestamptz,text,uuid)` | yes | no | yes |
| `reverse_investor_settlement_payment(uuid,text)` | yes | no | yes |
| `reverse_project_owner_closure_payment(uuid,text)` | yes | no | yes |

All 14 have explicit `search_path=pg_catalog, public, pg_temp` except that this does not mitigate their missing tenant authorization. The legacy `current_user_role()` is also SECURITY DEFINER and globally resolves the owner role.

## Development reference behavior

A corresponding read-only catalog review on Development project `buvaukrdvsxvfynwyoku` confirmed the intended pattern:

- Sensitive implementations reside in the non-exposed `private` schema as SECURITY DEFINER functions.
- Public API functions are SECURITY INVOKER SQL wrappers calling the private implementations.
- The private implementation begins with tenant-record guards such as `private.require_financial_record_org(table_name, record_id)`, and uses an organization-aware role resolver.
- `public.current_user_role()` is an invoker wrapper over `private.current_user_role()`; the private resolver maps the active organization membership role to the legacy role string.
- The authenticated 9-argument idempotent `record_and_post_transaction(..., p_request_id)` is the supported write path. The legacy 8-argument overload is intentionally not executable by authenticated users.

The Development implementation is a reference, not a drop-in migration: Production has a different schema/migration history and currently lacks the tenant columns/control plane.

## Required Production port — do not apply yet

1. Complete the organization control plane and tenant columns on a restored Production clone, following the existing Phase 01–06 drafts.
2. Create/verify the private organization-aware role resolver and `require_financial_record_org` helper on the clone.
3. Port each of the 13 business RPC implementations using the exact Production table/column shapes, moving implementations to `private` and exposing SECURITY INVOKER wrappers with the same public signatures used by the frontend.
4. Verify every referenced record ID, not just the primary argument: project, person, account, settlement/allocation/payment, closure, reservation/deposit/refund, sale/unit, and any linked transaction/journal records.
5. Preserve the 9-argument idempotent transaction RPC and keep the 8-argument overload unavailable to API roles.
6. Keep privileged internal reversal helpers private or tightly restricted; do not make them a direct authenticated API.
7. Port role permissions and subscription gating exactly, including owner-only approval/reversal operations and operator/accountant distinctions.
8. Review trigger functions and views separately; a secure RPC wrapper alone does not secure trigger side effects or SECURITY DEFINER views.
9. Test on a restored clone with two organizations and cross-tenant UUID substitution attempts, as well as legitimate owner/operator/accountant workflows, idempotent retries, balanced journals, and settlement/reversal behavior.
10. Only after restore rehearsal and successful tests, prepare a reviewed forward-only Production release. Never replay the Development migration history wholesale.

## Explicit non-actions

- No SQL DDL/DML was executed on Production.
- No Production function, grant, policy, table, or data was changed.
- No reset script or cutover draft was executed.
- Do not claim the Production RPC layer is tenant-safe until the clone tests pass.

## Frontend build verification

GitHub Actions workflow `Build Khaled Finance` completed successfully for branch `commercial-v2`, commit `64b32e1f1b6b54ac4c75256fb06dc5a1974e4757` (run `46570098276`, job `build`; Install dependencies and Build application both succeeded). This verifies that commit's build only; it is not a Production deployment or database verification.


## Trigger and view comparison (read-only follow-up)

### Tenant-assignment triggers

- Development has tenant-assignment triggers calling `private.assign_financial_organization_id()` on the existing financial tables (including accounts, agreements, journal entries/lines, projects, transactions, settlements, and real-estate tables).
- Production currently has **zero** such tenant-assignment triggers in its legacy schema.
- This is an additional cutover dependency: when Phase 02 adds `organization_id`, the Production release must install and test the tenant assignment trigger on every applicable table, with safeguards against caller-supplied or mismatched organization IDs. Do not rely on the frontend to set tenant IDs.

### Trigger functions requiring specific port/review

- Production `convert_active_reservations_on_unit_sale()` is SECURITY DEFINER, uses the legacy global `public.current_user_role()`, and has no organization guard in its body. Development's corresponding trigger function checks organization ownership in the implementation.
- Production `allocate_unit_receipt_to_installments()` is SECURITY DEFINER and has no explicit organization guard. Its safety must be demonstrated through tenant-aware parent/child constraints and trigger ordering on the restored clone, or the function must be ported with an explicit tenant check.
- Production `protect_user_profile_role()` is SECURITY DEFINER and depends on the legacy global role resolver. This trigger belongs to the legacy profile model; it must be reconciled with the new organization membership role model without breaking the two existing owner/operator identities.
- Unit status synchronization and other trigger bodies must be compared and retained where business behavior is required; do not replace them wholesale with Development copies.

### Views

- Production has 5 public views; Development has 6 (the additional Development view is `commercial_stock_balances`).
- All 5 Production views and all 6 Development views returned `security_invoker=true` in the live catalog check.
- Keep the existing invoker property and verify grants/RLS on all underlying tables after the Production tenant migration. The extra Development stock view depends on the new commercial stock tables and belongs to the new-table rollout.

## Frontend RPC call graph confirmation

The current `src/App.tsx` frontend calls the following RPCs directly:

- `prepare_project_settlement_v2(p_settlement_id)`
- `approve_project_settlement(p_settlement_id)`
- `record_investor_settlement_payment(..., p_request_id)`
- `record_and_post_transaction(..., p_request_id)` (including investor capital returns and normal transaction entry)
- `edit_transaction(..., p_request_id)`
- `reverse_investor_settlement_payment(p_payment_id,p_reason)`
- `record_unit_reservation_deposit(..., p_request_id)`
- `record_unit_reservation_deposit_refund(..., p_request_id)`
- `record_project_owner_closure_payment(..., p_request_id)`
- `reverse_project_owner_closure_payment(p_payment_id,p_reason)`

This confirms the UI uses `prepare_project_settlement_v2`, not the older `prepare_project_settlement` function. The Production port must retain these exact public RPC names and parameter names/types, unless a coordinated frontend change is made and tested. The Development private implementations are not to be called directly from the browser.


## Phase 10 — tenant assignment trigger draft

Added `supabase/release/production_cutover_10_tenant_assignment_triggers_draft.sql` (draft only, not executed).

- The trigger body is sourced from the live Development definition of `private.assign_financial_organization_id()`.
- Its parent-record lookup helper `private.financial_record_organization_id(text,uuid)` is included in the draft with the Development allowlist of supported parent tables. Dynamic SQL is constrained by that fixed allowlist and uses `format('%I', p_table)` plus a bound UUID parameter.
- The draft installs `BEFORE INSERT OR UPDATE` triggers on the 27 existing tenant-scoped financial/real-estate tables plus the new `project_owner_capital_closure_payments` table (28 total), matching the live Development trigger inventory.
- Production read-only preflight verified that every legacy column referenced by the trigger body exists in the current Production schema (no missing required columns). The new table is created in Phase 04.
- The trigger's role check is intentionally upgraded to `private.has_financial_role(...)` rather than copying Development's older `private.has_org_role(...)`, so Phase 06 subscription entitlement gating applies to new writes too.
- Guarded on the restored clone: required helpers, all 28 tables, `organization_id` on each table, and absence of pre-existing trigger names. It does not backfill or rewrite existing rows.
- No Production DDL/DML was executed. The draft still requires a complete restored-clone rehearsal, including parent/child organization mismatch tests and INSERT/UPDATE tests for each relationship family.


## RPC implementation parity check

A further catalog comparison confirmed that all 13 Production business RPCs have corresponding tenant-aware private implementations in Development, with matching function names and argument signatures. The Development private versions include `private.require_financial_record_org(...)` guards (or equivalent tenant-aware checks) and the intended role/subscription logic.

However, the Production public implementation bodies and Development private implementation bodies are **not byte-identical**. Therefore the Production port must not be reduced to a blind `ALTER FUNCTION ... SET SCHEMA private` operation or a wrapper-only change. Each Production RPC needs a deliberate body-level port/reconciliation against its current Production definition, while retaining its current frontend signature and business behavior. The 8-argument non-idempotent transaction overload must remain unavailable to authenticated users; the 9-argument request-ID overload is the supported frontend path.

Read-only Development catalog also confirms:
- Public wrappers for the business RPCs are SECURITY INVOKER.
- Their private implementations are SECURITY DEFINER.
- The 8-argument private transaction implementation is not executable by authenticated; the 9-argument private overload is.
- Public 8-argument transaction wrapper is not executable by authenticated; public 9-argument wrapper is.
