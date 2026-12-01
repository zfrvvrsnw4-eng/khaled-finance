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
