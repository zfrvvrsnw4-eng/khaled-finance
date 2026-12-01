# Mizan Doc Production schema dependency manifest

Status: engineering inventory, not an executable migration.

## Existing Production tables receiving tenant scope (27)

`accounts`, `agreements`, `audit_logs`, `journal_entries`, `journal_lines`, `party_loss_ledger`, `party_loss_recovery_links`, `people`, `project_closure_payments`, `project_closures`, `project_cost_entries`, `project_settlements`, `project_units`, `projects`, `settlement_agreement_snapshots`, `settlement_allocations`, `settlement_payments`, `transaction_audit_log`, `transactions`, `unit_installment_allocations`, `unit_installments`, `unit_reservation_deposit_applications`, `unit_reservation_deposit_refunds`, `unit_reservation_deposits`, `unit_reservations`, `unit_sale_receipts`, `unit_sales`.

## New tenant-scoped tables absent from Production (18)

Four are part of the control plane and are created in Phase 01:
- `organization_members` — organization and Auth user membership.
- `subscriptions` — organization subscription state.
- `billing_events` — provider event idempotency/audit.
- `organization_settings` — tenant settings.

Fourteen additional business/billing tables still need Production-specific CREATE TABLE drafts:
- `organization_invitations` — depends on `organizations` and `auth.users`; DDL source: `20261123150612_secure_organization_invitations.sql`.
- `project_owner_capital_movements` — depends on `projects`, `journal_entries`, and itself; DDL source: `20261124144209_create_project_owner_capital_ledger.sql`.
- `settlement_owner_capital_snapshots` — depends on `project_settlements` and `projects`; definition must be extracted from the owner-capital settlement integration migration.
- `project_owner_capital_closure_payments` — depends on `project_closures`, `accounts`, `transactions`, and `journal_entries`; DDL source: `20261124145143_separate_owner_capital_closure_entitlement.sql`.
- `unit_sale_refunds` — depends on `unit_sales`, `unit_sale_receipts`, `accounts`, `transactions`, and `journal_entries`; DDL source: `20261124205056_add_unit_sale_refund_and_cancellation.sql`.
- `unit_sale_cancellations` — depends on `unit_sales`; DDL source: `20261124205056_add_unit_sale_refund_and_cancellation.sql`.
- `unit_reservation_deposit_application_reversals` — depends on `unit_reservation_deposit_applications` and `journal_entries`; DDL source: `20261124205928_support_reused_reservation_deposit_after_sale_cancellation.sql`.
- `unit_sale_reservation_links` — depends on `unit_sales` and `unit_reservations`; DDL source: `20261124210459_link_unit_sale_to_converted_reservation.sql`.
- `commercial_product_categories` — commercial inventory master data; extract full DDL/index/policy source from `commercial_inventory_foundation`.
- `commercial_products` — depends on product categories.
- `commercial_warehouses` — optionally depends on `projects`.
- `commercial_stock_movements` — depends on products, warehouses, projects, and `auth.users`.
- `subscription_payment_orders` — depends on `organizations`, `subscription_plans`, and `auth.users`; extract from the Paymob subscription checkout migration.
- `paymob_duplicate_charge_alerts` — depends on `subscription_payment_orders` and `auth.users`; DDL source: `20261201003506_detect_paymob_duplicate_charges.sql`.

## Non-tenant control-plane tables

These are also absent from Production and are included in Phase 01:
- `organizations`
- `platform_admins`
- `subscription_plans`
- `platform_audit_logs`

`user_profiles` already exists in Production and is retained as the legacy identity bridge; it is not copied from Development.

## Important dependency and compatibility rules

1. Create `organizations` before any table with an organization FK.
2. Add `organization_id` and the unique key `(organization_id,id)` to all 27 legacy tables before creating any composite tenant FK into them.
3. New tenant tables must use composite tenant FKs where they reference tenant-owned rows. Do not use single-ID FKs alone for tenant-owned references.
4. Preserve original delete behavior, unique constraints, partial indexes, check constraints, and idempotency keys.
5. The owner-capital ledger and its settlement snapshot are required by the latest commercial settlement model; do not omit them.
6. Inventory and Paymob DDL must be extracted from the actual source migrations and reviewed with their policies, indexes, and RPCs; do not reconstruct these from column lists alone.
7. Do not copy Development rows, test organizations, subscriptions, invitations, payment orders, or platform-admin records into Production.
8. Paymob checkout remains deferred for initial launch by the user's prior decision. Its verified webhook/payment-processing security should remain in the codebase, but payment activation must not be simulated.

## Completed draft packages added after the initial manifest

- `supabase/release/production_cutover_04_new_tenant_tables_draft.sql` — CREATE TABLE definitions for all 14 missing tenant tables, including owner-capital accounting, settlement snapshots, unit-sale lifecycle, commercial inventory, subscription payment orders, and Paymob duplicate-charge alerts.
- `supabase/release/production_cutover_05_new_table_indexes_draft.sql` — indexes and uniqueness rules taken from the Development catalog, including idempotency, pending invitation/payment uniqueness, stock lookups, and reversal guards.
- `supabase/release/production_cutover_06_new_table_rls_and_grants_draft.sql` — tenant-context helpers, RLS, and least-privilege grants for the 14 new tables.

Security review note: the Development warehouse insert/update policy expression contained a tautology `p.organization_id = p.organization_id`. The Production draft corrects it to compare `p.organization_id = commercial_warehouses.organization_id`, preventing a project from another organization from passing that check.

The new-table policy model deliberately keeps direct writes disabled for owner-capital ledgers, settlement snapshots, refunds, cancellations, deposit reversals, sale links, stock movements, subscription payment orders, and Paymob duplicate-charge alerts. Those tables are read-only to authenticated tenant users, or entirely hidden for the duplicate-charge alert table. Commercial product/category/warehouse records permit scoped insert/update only.

## Current implementation progress

- Phase 01 control-plane + Mizan Doc owner/operator bootstrap: draft committed.
- Phase 02 tenant columns for the 27 legacy tables: draft committed.
- Phase 03 composite tenant foreign keys for the existing Production FK graph: draft committed.
- Legacy test-data reset: draft committed; explicitly resets the standalone journal-entry number sequence.
- Phase 04 creation of the 14 additional tenant tables: draft committed.
- Phase 05 indexes and uniqueness for the 14 tables: draft committed.
- Phase 06 RLS and least-privilege grants for the 14 tables: draft committed.
- Remaining: tenant-scope triggers/RPC rewrites and grants for legacy financial write APIs; views/security_invoker review; full pre/postflight and restore rehearsal.
- Production reset, DDL, and migrations: not executed.


## Additional security corrections

The Development warehouse insert/update policy contained a tautological comparison. The Production draft compares the referenced project's `organization_id` to the warehouse's `organization_id`.

The Phase 06 tenant helpers were aligned with Development's actual subscription access logic:
- organization status must be active;
- trial access ends at the exact trial end timestamp;
- paid active access requires a future current-period end;
- past-due access is limited to the configured seven-day grace period;
- financial role checks also require active financial access;
- single-membership fallback uses `array_agg(...)[1]` rather than unsupported `min(uuid)`;
- helper functions are created in dependency order.

Phase 07 read-only postflight script: `supabase/release/production_cutover_07_postflight_readonly.sql`.


## Legacy financial RPC and trigger review

- Read-only review script: `supabase/release/production_cutover_08_legacy_rpc_trigger_review_readonly.sql`.
- The 9-argument idempotent `record_and_post_transaction` is the authenticated transaction-write RPC; the legacy 8-argument overload is not executable by authenticated users in Development and should not be wired into the client.
- `reverse_transaction_journal` is intentionally not directly executable by authenticated users. Privileged edit/cancel functions call it only after their own authorization and tenant checks.
- `prepare_project_settlement(uuid)` public wrapper is not executable by authenticated users in Development. Confirm whether the product uses a trusted Edge Function path before copying its grant model to Production.
- Production-specific legacy RPC port remains blocked until all 27 tenant assignment triggers, financial role checks, subscription gates, views, and function grants are derived from exact live Development definitions and validated on a restored clone.


## Production legacy RPC hardening blocker

Production Security Issues reports 14 authenticated-callable public SECURITY DEFINER functions. A catalog check confirms all 14 use the legacy `public.current_user_role()` helper, do not reference `organization_id`, and have explicit but pre-SaaS search paths. The helper reads the global legacy `user_profiles` table.

Do not promote this Production RPC layer to multi-tenant service as-is. Port the Development sequence that:
1. moves the tenant-aware role resolver into `private`;
2. changes `public.current_user_role()` into a SECURITY INVOKER wrapper that resolves the active organization's membership role;
3. moves financial SECURITY DEFINER implementations into `private` and exposes only SECURITY INVOKER wrappers;
4. adds record-level organization guards and subscription-aware authorization;
5. preserves idempotent RPC signatures and least-privilege grants.

Read-only audit: `supabase/release/production_cutover_09_legacy_role_and_definer_gap_readonly.sql`.
No Production schema or data changes have been made.
