# Mizan Doc — authoritative Development migration reconciliation

**Checked:** 2026-12-01 (read-only comparison)

## Exact comparison

- Git branch: `commercial-v2`
- Supabase Development project: `buvaukrdvsxvfynwyoku`
- SQL migration files in branch: **188**
- Applied versions in Development migration ledger: **140**
- Exact version matches: **93**
- Branch files not recorded as applied in Development: **95**
- Applied Development versions with no same-version SQL file in branch: **47**
- Duplicate version prefixes in branch: **0**

An exact set comparison (not a comparison against only the highest timestamp) shows substantial migration-history drift. Earlier notes that described only 15 pending migrations were incorrect and are superseded by this report.

## Branch migration files not recorded as applied in Development

- `20261122203634_harden_function_search_paths_and_internal_function_grants.sql`
- `20261122204338_add_missing_foreign_key_indexes.sql`
- `20261122205050_add_owner_approved_settlement_workflow.sql`
- `20261122205305_lock_settlement_ledger_writes_behind_validated_rpc.sql`
- `20261122205313_restrict_new_settlements_to_unapproved_drafts.sql`
- `20261122205411_exclude_terminated_open_ended_agreements_from_settlements.sql`
- `20261122205430_fix_settlement_preparation_auth_guard.sql`
- `20261122205738_prevent_overlapping_project_settlements.sql`
- `20261122210230_enforce_account_links_and_post_opening_balances.sql`
- `20261122210411_protect_account_identity_after_journal_usage.sql`
- `20261122211759_add_safe_investor_settlement_payout.sql`
- `20261122212104_require_accounting_links_for_settlement_payments.sql`
- `20261122212131_protect_settlement_payment_transactions_from_generic_cancellation.sql`
- `20261122212218_add_audited_investor_settlement_payment_reversal.sql`
- `20261122212229_exclude_reversed_settlement_payments_from_paid_totals.sql`
- `20261122212333_index_settlement_payment_reversal_foreign_keys.sql`
- `20261122212349_audit_reversed_settlement_payouts.sql`
- `20261122212541_restrict_internal_transaction_reversal_helper.sql`
- `20261122212711_prevent_investor_overwithdrawal_of_shared_project_capital.sql`
- `20261122212728_keep_transaction_edits_atomic_with_investor_capital_validation.sql`
- `20261122212836_serialize_investor_capital_withdrawals.sql`
- `20261122213109_prevent_cash_overdrafts_on_expenses_and_transfers_v2.sql`
- `20261122213117_audit_investor_settlement_payment_creation.sql`
- `20261122213542_count_only_approved_project_losses_in_party_loss_balance.sql`
- `20261122213717_require_matching_currencies_for_all_transactions.sql`
- `20261122213957_allow_project_funds_to_cash_transfers_with_scope_validation.sql`
- `20261122214453_project_closure_reconciliation_workflow.sql`
- `20261122214628_correct_project_closure_capital_reconciliation.sql`
- `20261122214644_block_new_transactions_after_project_completion.sql`
- `20261122214804_index_project_closure_foreign_keys.sql`
- `20261122215007_owner_profit_payout_after_project_closure.sql`
- `20261122215246_index_project_closure_payment_foreign_keys.sql`
- `20261122215321_harden_project_closure_and_owner_payout_integrity.sql`
- `20261122215349_prevent_payouts_from_test_accounts.sql`
- `20261122215402_allow_shared_cash_accounts_for_owner_closure_payout.sql`
- `20261122215523_enforce_owner_payout_non_test_cash_account.sql`
- `20261122215809_recognize_owner_profit_payable_at_project_closure.sql`
- `20261122215830_block_closure_with_future_terminated_agreements.sql`
- `20261122220208_validate_owner_payable_balance_before_payment.sql`
- `20261122220359_require_project_scoped_cash_for_owner_closure_payout.sql`
- `20261122220552_prevent_overlapping_project_settlement_periods.sql`
- `20261122220706_require_egp_currency_for_project_closure_reconciliation.sql`
- `20261122220749_accrue_investor_profit_payable_on_settlement_approval.sql`
- `20261122220829_fix_investor_profit_payout_liability_account_reference.sql`
- `20261122221015_reject_test_cash_accounts_during_project_closure.sql`
- `20261122221632_enforce_egp_only_until_fx_support.sql`
- `20261122221701_require_credit_egp_payable_accounts.sql`
- `20261123124500_guard_unit_sale_cancellation_and_history.sql`
- `20261123125000_pin_remaining_security_definer_search_paths.sql`
- `20261123125500_create_unit_customer_statement_views.sql`
- `20261125033100_harden_automatic_project_closure_rpc_grants.sql`
- `20261125034600_scope_account_purge_preview_to_tenant.sql`
- `20261125041001_add_owner_safe_opening_balance_reversal.sql`
- `20261125041002_allow_owner_delete_unused_archived_accounts.sql`
- `20261125153000_grant_authenticated_delete_on_accounts.sql`
- `20261125160000_fix_project_closure_capital_funding.sql`
- `20261127100000_commercial_inventory_foundation.sql`
- `20261127101000_commercial_inventory_tenant_foreign_keys.sql`
- `20261127102000_commercial_inventory_fk_indexes.sql`
- `20261127103000_validate_commercial_warehouse_projects.sql`
- `20261128130000_add_commercial_customer_supplier_profiles.sql`
- `20261129120000_add_owner_only_manual_subscription_activation.sql`
- `20261129133000_configure_paid_tiers_and_enforce_plan_limits.sql`
- `20261129134500_allow_trial_owner_bootstrap_before_subscription.sql`
- `20261129140001_run_project_plan_guard_after_tenant_assignment.sql`
- `20261129140002_set_three_users_for_all_subscription_tiers.sql`
- `20261129141000_enforce_investment_and_real_estate_plan_features.sql`
- `20261129150000_add_paymob_subscription_checkout_and_payment_ledger.sql`
- `20261129152000_accept_delayed_verified_paymob_payment_callbacks.sql`
- `20261129153000_prevent_duplicate_pending_subscription_checkouts.sql`
- `20261129154000_keep_failed_paymob_attempts_retryable_until_expiry.sql`
- `20261130134000_harden_paymob_payment_processor_search_path.sql`
- `20261201010000_paymob_duplicate_alert_admin_workflow.sql`
- `20261201012000_enforce_paymob_refund_confirmation.sql`
- `20261201014000_harden_paymob_admin_rpc_surface.sql`
- `20261201015000_harden_platform_subscription_activation_rpc.sql`
- `20261201015500_index_paymob_alert_resolver.sql`
- `20261201016000_distinguish_paymob_callback_replay.sql`
- `20261201017000_explicitly_deny_client_access_to_private_reversals.sql`
- `20261201150000_scope_idempotency_keys_by_organization.sql`
- `20261201170000_strict_payment_replay_payloads.sql`
- `20261201180000_scope_unit_reservation_idempotency.sql`
- `20261201190000_scope_cost_and_unit_sale_idempotency.sql`
- `20261201200000_harden_owner_capital_closure_payment_replay.sql`
- `20261201210000_scope_legacy_request_id_constraints.sql`
- `20261201220000_scope_unit_sale_cancellation_request_ids.sql`
- `20261201230000_harden_unit_sale_cancellation_replay.sql`
- `20261201240000_protect_owner_capital_closure_payout_cancellation.sql`
- `20261201250000_scope_dedicated_payout_reversals.sql`
- `20261201260000_harden_stock_movement_and_project_close_replay.sql`
- `20261201270000_harden_edit_transaction_replay_and_payout_guards.sql`
- `20261201280000_scope_unit_sale_cancellation_lock.sql`
- `20261201290100_reactivate_investor_payable_after_payout_reversal.sql`
- `20261201310000_grant_people_update_for_commercial_parties.sql`
- `20261201320000_retire_commercial_inventory_client_access.sql`

## Applied Development migration versions missing from the branch

- `20261125032844` — `harden_automatic_project_closure_rpc_grants`
- `20261125033900` — `allow_owner_delete_unused_archived_accounts`
- `20261125035131` — `scope_account_purge_preview_to_tenant`
- `20261125040747` — `add_owner_safe_opening_balance_reversal`
- `20261125123757` — `grant_authenticated_account_delete_with_rls`
- `20261125145239` — `fix_project_closure_capital_funding`
- `20261127153937` — `commercial_inventory_foundation`
- `20261127154252` — `commercial_inventory_tenant_foreign_keys`
- `20261127154324` — `commercial_inventory_fk_indexes`
- `20261127154752` — `validate_commercial_warehouse_projects`
- `20261128130931` — `add_commercial_customer_supplier_profiles`
- `20261129112208` — `configure_paid_tiers_and_enforce_plan_limits`
- `20261129112321` — `allow_trial_owner_bootstrap_before_subscription`
- `20261129112638` — `set_three_users_for_all_subscription_tiers`
- `20261129112749` — `run_project_plan_guard_after_tenant_assignment`
- `20261129113135` — `enforce_investment_and_real_estate_plan_features`
- `20261129121909` — `add_paymob_subscription_checkout_and_payment_ledger`
- `20261129122034` — `accept_delayed_verified_paymob_payment_callbacks`
- `20261129122317` — `prevent_duplicate_pending_subscription_checkouts`
- `20261129122647` — `keep_failed_paymob_attempts_retryable_until_expiry`
- `20261130131239` — `harden_paymob_payment_processor_search_path`
- `20261201004048` — `paymob_duplicate_alert_admin_workflow`
- `20261201004121` — `enforce_paymob_refund_confirmation`
- `20261201004254` — `harden_paymob_admin_rpc_surface`
- `20261201004338` — `harden_platform_subscription_activation_rpc`
- `20261201004438` — `index_paymob_alert_resolver`
- `20261201004439` — `distinguish_paymob_callback_replay`
- `20261201004621` — `explicit_private_reversal_deny_policy`
- `20261201125332` — `scope_idempotency_keys_by_organization`
- `20261201125718` — `strict_payment_replay_payloads`
- `20261201130053` — `scope_unit_reservation_idempotency`
- `20261201130220` — `scope_cost_and_unit_sale_idempotency`
- `20261201130315` — `harden_owner_capital_closure_payment_replay`
- `20261201130539` — `scope_legacy_request_id_constraints`
- `20261201130617` — `scope_unit_sale_cancellation_request_ids`
- `20261201130746` — `harden_unit_sale_cancellation_replay`
- `20261201131322` — `protect_owner_capital_closure_payout_cancellation`
- `20261201131447` — `scope_dedicated_payout_reversals`
- `20261201131652` — `harden_stock_movement_and_project_close_replay`
- `20261201131917` — `harden_edit_transaction_replay_and_payout_guards`
- `20261201131953` — `scope_unit_sale_cancellation_lock`
- `20261201132949` — `grant_authenticated_stock_movement_rpc`
- `20261201133130` — `restore_commercial_inventory_authenticated_access`
- `20261201133223` — `grant_people_update_for_commercial_parties`
- `20261201151422` — `reactivate_investor_payable_after_payout_reversal`
- `20261201153211` — `retire_commercial_inventory_client_access`
- `20261201160124` — `restrict_direct_financial_org_lookup`

## Safety decision

- Do **not** run `supabase db push`, bulk migration replay, `migration repair`, or any other migration command against Development or Production until every one of these versions has been reconciled.
- Do not infer that a branch file is safe to apply because its timestamp is lower or higher than the latest applied version. Supabase matches migrations by exact version.
- Do not create empty placeholder migrations for missing applied versions. A fresh environment needs a reproducible schema history, not fabricated no-op entries.
- Do not rewrite already-applied historical migrations. Recover original SQL from the authoritative source where available, or create a separately reviewed baseline/rebuild plan for fresh environments.
- The branch and live Development schema may contain equivalent effects under different migration versions. Inspect each difference against the live schema and the original migration intent before deciding whether to archive, reconstruct, or replace a file.
- Production remains outside this reconciliation; no Production DDL/DML was executed.
- This review was read-only. No database writes and no manual tests were performed.

## Recommended recovery sequence

1. Freeze all migration application in both environments.
2. Export the exact applied Development migration ledger and the complete branch file manifest (this report).
3. For each of the 47 applied-but-missing versions, recover the original SQL from the commit/authoritative migration source; if unavailable, document the missing provenance and do not fabricate it.
4. For each of the 94 branch-only versions, classify it as genuinely new, duplicate implementation already applied under another version, obsolete, or required for a clean rebuild.
5. Produce a single canonical migration history for future clean environments, with an explicit baseline strategy and no duplicate schema effects.
6. Only after reconciliation, rehearse on a disposable Development clone and update the release runbook. Production remains blocked pending a restorable backup and organization-aware tenant migration plan.

## Verification notes

- The branch contains 188 SQL migration files and no duplicate 14-digit version prefixes.
- The Development ledger contains 140 applied migration entries at the time of this check.
- Exact version intersection is 93; branch-only is 95; applied-only is 47.
- No changes were made to the Supabase migration ledger during this check.
## Filename remapping findings

A same-slug comparison of the 47 applied-only versions found **42 applied migrations whose descriptive slug appears in the branch under a different version prefix**. This strongly suggests filename/version renumbering after application, but it does not prove the SQL contents are byte-identical. Do not rename these files until their SQL is reconciled against the authoritative applied migration source.

| Applied Development version | Applied migration name | Branch filename with same slug |
|---|---|---|
| `20261125032844` | `harden_automatic_project_closure_rpc_grants` | `20261125033100_harden_automatic_project_closure_rpc_grants.sql` |
| `20261125033900` | `allow_owner_delete_unused_archived_accounts` | `20261125041002_allow_owner_delete_unused_archived_accounts.sql` |
| `20261125035131` | `scope_account_purge_preview_to_tenant` | `20261125034600_scope_account_purge_preview_to_tenant.sql` |
| `20261125040747` | `add_owner_safe_opening_balance_reversal` | `20261125041001_add_owner_safe_opening_balance_reversal.sql` |
| `20261125145239` | `fix_project_closure_capital_funding` | `20261125160000_fix_project_closure_capital_funding.sql` |
| `20261127153937` | `commercial_inventory_foundation` | `20261127100000_commercial_inventory_foundation.sql` |
| `20261127154252` | `commercial_inventory_tenant_foreign_keys` | `20261127101000_commercial_inventory_tenant_foreign_keys.sql` |
| `20261127154324` | `commercial_inventory_fk_indexes` | `20261127102000_commercial_inventory_fk_indexes.sql` |
| `20261127154752` | `validate_commercial_warehouse_projects` | `20261127103000_validate_commercial_warehouse_projects.sql` |
| `20261128130931` | `add_commercial_customer_supplier_profiles` | `20261128130000_add_commercial_customer_supplier_profiles.sql` |
| `20261129112208` | `configure_paid_tiers_and_enforce_plan_limits` | `20261129133000_configure_paid_tiers_and_enforce_plan_limits.sql` |
| `20261129112321` | `allow_trial_owner_bootstrap_before_subscription` | `20261129134500_allow_trial_owner_bootstrap_before_subscription.sql` |
| `20261129112638` | `set_three_users_for_all_subscription_tiers` | `20261129140002_set_three_users_for_all_subscription_tiers.sql` |
| `20261129112749` | `run_project_plan_guard_after_tenant_assignment` | `20261129140001_run_project_plan_guard_after_tenant_assignment.sql` |
| `20261129113135` | `enforce_investment_and_real_estate_plan_features` | `20261129141000_enforce_investment_and_real_estate_plan_features.sql` |
| `20261129121909` | `add_paymob_subscription_checkout_and_payment_ledger` | `20261129150000_add_paymob_subscription_checkout_and_payment_ledger.sql` |
| `20261129122034` | `accept_delayed_verified_paymob_payment_callbacks` | `20261129152000_accept_delayed_verified_paymob_payment_callbacks.sql` |
| `20261129122317` | `prevent_duplicate_pending_subscription_checkouts` | `20261129153000_prevent_duplicate_pending_subscription_checkouts.sql` |
| `20261129122647` | `keep_failed_paymob_attempts_retryable_until_expiry` | `20261129154000_keep_failed_paymob_attempts_retryable_until_expiry.sql` |
| `20261130131239` | `harden_paymob_payment_processor_search_path` | `20261130134000_harden_paymob_payment_processor_search_path.sql` |
| `20261201004048` | `paymob_duplicate_alert_admin_workflow` | `20261201010000_paymob_duplicate_alert_admin_workflow.sql` |
| `20261201004121` | `enforce_paymob_refund_confirmation` | `20261201012000_enforce_paymob_refund_confirmation.sql` |
| `20261201004254` | `harden_paymob_admin_rpc_surface` | `20261201014000_harden_paymob_admin_rpc_surface.sql` |
| `20261201004338` | `harden_platform_subscription_activation_rpc` | `20261201015000_harden_platform_subscription_activation_rpc.sql` |
| `20261201004438` | `index_paymob_alert_resolver` | `20261201015500_index_paymob_alert_resolver.sql` |
| `20261201004439` | `distinguish_paymob_callback_replay` | `20261201016000_distinguish_paymob_callback_replay.sql` |
| `20261201125332` | `scope_idempotency_keys_by_organization` | `20261201150000_scope_idempotency_keys_by_organization.sql` |
| `20261201125718` | `strict_payment_replay_payloads` | `20261201170000_strict_payment_replay_payloads.sql` |
| `20261201130053` | `scope_unit_reservation_idempotency` | `20261201180000_scope_unit_reservation_idempotency.sql` |
| `20261201130220` | `scope_cost_and_unit_sale_idempotency` | `20261201190000_scope_cost_and_unit_sale_idempotency.sql` |
| `20261201130315` | `harden_owner_capital_closure_payment_replay` | `20261201200000_harden_owner_capital_closure_payment_replay.sql` |
| `20261201130539` | `scope_legacy_request_id_constraints` | `20261201210000_scope_legacy_request_id_constraints.sql` |
| `20261201130617` | `scope_unit_sale_cancellation_request_ids` | `20261201220000_scope_unit_sale_cancellation_request_ids.sql` |
| `20261201130746` | `harden_unit_sale_cancellation_replay` | `20261201230000_harden_unit_sale_cancellation_replay.sql` |
| `20261201131322` | `protect_owner_capital_closure_payout_cancellation` | `20261201240000_protect_owner_capital_closure_payout_cancellation.sql` |
| `20261201131447` | `scope_dedicated_payout_reversals` | `20261201250000_scope_dedicated_payout_reversals.sql` |
| `20261201131652` | `harden_stock_movement_and_project_close_replay` | `20261201260000_harden_stock_movement_and_project_close_replay.sql` |
| `20261201131917` | `harden_edit_transaction_replay_and_payout_guards` | `20261201270000_harden_edit_transaction_replay_and_payout_guards.sql` |
| `20261201131953` | `scope_unit_sale_cancellation_lock` | `20261201280000_scope_unit_sale_cancellation_lock.sql` |
| `20261201133223` | `grant_people_update_for_commercial_parties` | `20261201310000_grant_people_update_for_commercial_parties.sql` |
| `20261201151422` | `reactivate_investor_payable_after_payout_reversal` | `20261201290100_reactivate_investor_payable_after_payout_reversal.sql` |
| `20261201153211` | `retire_commercial_inventory_client_access` | `20261201320000_retire_commercial_inventory_client_access.sql` |

Five applied versions have no same-slug branch file:
- `20261125123757 grant_authenticated_account_delete_with_rls` — branch has a differently named account-delete grant file; compare intent and exact SQL.
- `20261201004621 explicit_private_reversal_deny_policy` — branch has a differently named private-reversal denial file; compare exact SQL.
- `20261201132949 grant_authenticated_stock_movement_rpc` — intentionally not retained as a branch migration because general inventory is retired in Mizan Doc.
- `20261201133130 restore_commercial_inventory_authenticated_access` — intentionally not retained because it conflicts with the final retired-inventory access state.
- `20261201160124 restrict_direct_financial_org_lookup` — no same-slug branch file; recover the applied SQL or document the authoritative source.

The 42 same-slug pairs should be treated as **candidate version renames only**, not confirmed equivalents. The branch-only count remains 95 and includes older legacy migration files as well as the later same-slug candidates. No file renames or database changes were performed in this comparison.

## Production migration comparison — read-only (2026-12-01)

The same exact-version comparison was run against Production project `vfjplrmaduoxhgpcwtsr`:

- Production applied migration entries: **63**.
- Branch SQL files: **188**.
- Exact version matches: **50**.
- Branch files not recorded as applied in Production: **138**.
- Production applied versions with no same-version file in the branch: **13**.

The 13 Production-only migration versions are:
- `20261123000720` — `block_arabic_test_accounts_in_payouts`
- `20261123001215` — `add_real_estate_units_and_sales`
- `20261123001232` — `secure_unit_receipt_insert_and_fix_sales_summary`
- `20261123001253` — `add_real_estate_cost_classification`
- `20261123001308` — `atomic_project_cost_recording`
- `20261123001537` — `link_real_estate_receipts_and_costs_to_chart_of_accounts`
- `20261123001547` — `synchronize_unit_status_with_sale_contract`
- `20261123001639` — `restrict_real_estate_records_to_active_projects`
- `20261123001801` — `grant_real_estate_unit_and_sale_operations`
- `20261123001901` — `add_real_estate_projected_and_collected_profit`
- `20261123002012` — `guard_unit_sale_receipts_against_overcollection`
- `20261123002110` — `require_real_estate_units_settled_before_project_closure`
- `20261123002130` — `add_unit_installment_schedule_and_receipt_allocations`

These missing Production versions cover original real-estate unit/sale, receipt, cost, status synchronization, project closure, and installment allocation functionality. Their schema effects are present in the Production baseline inventory, but their original SQL files are not represented under the same versions in the current branch. This is another reason not to replay the branch migration directory into Production.

Combined release implication:
- Development and Production each have a different exact-version relationship to the branch.
- Production has 13 applied versions missing from the branch; Development has 47 applied versions missing from the branch.
- Do not attempt to solve this by bulk replay or by marking all versions applied. Build a canonical, reviewed baseline/reconciliation plan that accounts for both environments' schema and historical data.
- No Production or Development database writes were performed for this comparison.


## Runtime verification of the applied-only financial lookup migration (2026-12-01)

The Development database was inspected read-only for the applied-only version `20261201160124 restrict_direct_financial_org_lookup`. The current runtime definition of `private.financial_record_organization_id(text,uuid)` was retrieved and confirms:

- The function is `SECURITY DEFINER` with a fixed search_path.
- It rejects table names outside an explicit allowlist of financial parent tables.
- It dynamically selects only `organization_id` by the requested record ID, using a bound UUID parameter.
- Direct EXECUTE is denied to both `authenticated` and `anon`.
- The function is used internally by `private.require_financial_record_org`, which checks the returned organization against `private.require_current_organization()` before allowing access.

This establishes that the security behavior represented by the missing applied-only migration is present in the live Development schema, but it does **not** recover the original SQL file or prove its exact historical contents. Keep the original version classified as applied-but-source-missing; do not fabricate a replacement historical migration or mark it again.

The same live inspection also confirmed `private.current_organization_id()` validates an explicit organization header against active membership and otherwise resolves an organization only when the authenticated user has exactly one active membership. `private.require_current_organization()` additionally requires active financial access and an allowed organization role.

No database writes, migration repairs, or manual tests were performed during this inspection.


## Production-only historical migration source recovery (2026-12-01)

A follow-up read-only recovery check compared the 13 Production-applied migration versions missing from the current `commercial-v2` branch against both the current `main` tree and GitHub commit history for each exact historical path.

Result: none of the 13 exact SQL paths exists in the current `main` tree, and GitHub path history returned zero commits for all 13 exact paths. The missing versions are:

- `20261123000720_block_arabic_test_accounts_in_payouts`
- `20261123001215_add_real_estate_units_and_sales`
- `20261123001232_secure_unit_receipt_insert_and_fix_sales_summary`
- `20261123001253_add_real_estate_cost_classification`
- `20261123001308_atomic_project_cost_recording`
- `20261123001537_link_real_estate_receipts_and_costs_to_chart_of_accounts`
- `20261123001547_synchronize_unit_status_with_sale_contract`
- `20261123001639_restrict_real_estate_records_to_active_projects`
- `20261123001801_grant_real_estate_unit_and_sale_operations`
- `20261123001901_add_real_estate_projected_and_collected_profit`
- `20261123002012_guard_unit_sale_receipts_against_overcollection`
- `20261123002110_require_real_estate_units_settled_before_project_closure`
- `20261123002130_add_unit_installment_schedule_and_receipt_allocations`

This means the migration ledger alone is not sufficient to reconstruct these SQL files. Do not fabricate historical migration contents from current schema objects, and do not mark these versions repaired. The safe recovery path is an authorized Production backup/restore or a Supabase schema/DDL export, followed by a forward-only Production reconciliation migration authored from observed schema and behavior. The current Production schema and data remain untouched.

## Latest Development preview verification (2026-12-01)

- Current branch head: `e74dc0801a06018b56337a5de5df8d3651b52393`.
- Cloudflare Pages Preview build and deploy both completed successfully for that exact commit.
- Preview URL: https://098a8630.khaled-finance.pages.dev
- Branch alias: https://commercial-v2.khaled-finance.pages.dev
- Preview is configured against Development Supabase project `buvaukrdvsxvfynwyoku`, not Production.
- GitHub frontend build, general build, migration-safety, and Cloudflare deployment checks completed successfully.
- Vercel checks remain failed because the GitHub author is not authorized for the connected Vercel team/project; this is an integration-access issue, not a Cloudflare build failure.
- This is a successful frontend build/deploy signal only; it is not an application acceptance test or Production-readiness approval.


## Runtime reconciliation of five same-slug Development migrations (2026-12-01)

Read-only inspection compared five branch files that are not recorded under their branch version numbers with the corresponding applied Development versions and current live runtime state. The comparison used the full current function definitions and effective grants, not slug similarity alone.

| Branch migration file | Applied Development version | Runtime finding |
|---|---|---|
| `20261201260000_harden_stock_movement_and_project_close_replay.sql` | `20261201131652` | The live private stock-movement function already has organization-scoped request locking, payload-identical replay checks, and item/warehouse locking. The live automatic project-close function already scopes advisory locks and row locks by organization and compares replay notes. |
| `20261201270000_harden_edit_transaction_replay_and_payout_guards.sql` | `20261201131917` | The live private edit function already has organization-scoped request replay, replacement-payload comparison, organization-scoped original/replacement transaction lookups and updates, and protection for settlement, project-closure, and owner-capital-closure payouts. |
| `20261201290100_reactivate_investor_payable_after_payout_reversal.sql` | `20261201151422` | The live private reversal function already reactivates the same inactive investor-profit-payable liability account after a qualifying payout reversal. |
| `20261201310000_grant_people_update_for_commercial_parties.sql` | `20261201133223` | The authenticated role already has INSERT, SELECT, and UPDATE on `public.people`. |
| `20261201320000_retire_commercial_inventory_client_access.sql` | `20261201153211` | The authenticated role has no table privileges on the five commercial inventory tables and no EXECUTE on either public or private stock-movement RPC. |

Decision:
- These five branch files are confirmed as **runtime-effect equivalents already present in Development**, although the live catalog cannot prove byte-for-byte identity with the original historical SQL.
- Do not apply them merely to repeat the already-present behavior. Keep the branch files and this evidence until the canonical migration-history strategy is approved; do not mark or repair migration versions based only on this runtime comparison.
- The stock/inventory access state is intentionally retired in Mizan Doc; historical tables and data remain preserved.
- Inspection was read-only. No database writes, migration repairs, or manual tests were performed.


## Additional Development runtime reconciliation — payout and unit-sale guards (2026-12-01)

A second read-only comparison reviewed three more branch-only migrations against their applied same-slug Development versions and live function definitions:

| Branch migration file | Applied Development version | Runtime finding |
|---|---|---|
| `20261201250000_scope_dedicated_payout_reversals.sql` | `20261201131447` | Both live private reversal routines already constrain payout and linked-transaction row locks/updates to the active organization: investor settlement payout reversal and project owner closure payout reversal. |
| `20261201280000_scope_unit_sale_cancellation_lock.sql` | `20261201131953` | Live `private.cancel_unit_sale` already uses an advisory lock key prefixed by the active organization ID. |
| `20261201240000_protect_owner_capital_closure_payout_cancellation.sql` | `20261201131322` | Live `private.cancel_transaction` already scopes the transaction lock/update to the active organization and blocks generic cancellation for owner-capital closure payout transactions. |

Decision:
- The three intended runtime effects are already present in Development; do not apply these files merely to repeat those protections.
- This is runtime-effect equivalence, not proof of byte-for-byte historical SQL identity. Keep migration history unrepaired until the canonical baseline/reconciliation plan is approved.
- Inspection was read-only. No database writes, migration repairs, or manual tests were performed.


## Supabase security advisor snapshot (2026-12-01)

A current Supabase Issues scan was run read-only against Development and Production (severity warning and above).

Development project `buvaukrdvsxvfynwyoku`:
- Security, performance, and health checks all completed.
- The only reported warning was disabled leaked-password protection.
- No additional warning-level database security, performance, or health findings were returned.
- The project remains on the Free organization plan; enabling native leaked-password protection requires an eligible paid plan. The existing UI warning is only a partial mitigation.

Production project `vfjplrmaduoxhgpcwtsr`:
- Security, performance, and health checks all completed.
- Warnings include disabled leaked-password protection and 14 authenticated-callable SECURITY DEFINER functions in the public schema.
- The 14 routines include settlement approval/preparation, transaction edit/cancel/post, project close, investor and owner payout creation/reversal, unit reservation deposit/refund operations, account opening-balance creation, and the legacy role helper.
- These findings align with the previously documented Production legacy authorization risk. Do not mass-revoke EXECUTE: some RPCs are application workflows and need an organization-aware authorization review and Production-specific remediation plan.
- No Production DDL/DML, privilege changes, or configuration changes were made.

This is an advisor snapshot, not proof of complete security or tenant-isolation correctness. The Development scan does not remove the separate migration-history reconciliation and release blockers.


## Additional Development runtime reconciliation — cost, receipt, refund, and cancellation replay (2026-12-01)

A third read-only comparison reviewed three more branch-only migrations against their applied same-slug Development versions and live catalog/function definitions:

| Branch migration file | Applied Development version | Runtime finding |
|---|---|---|
| `20261201190000_scope_cost_and_unit_sale_idempotency.sql` | `20261201130220` | Live project-cost, unit-sale receipt, and unit-sale refund RPCs already use active-organization request locks/lookups and compare the relevant replay payload fields before returning an existing record. |
| `20261201220000_scope_unit_sale_cancellation_request_ids.sql` | `20261201130617` | Both reversal/cancellation tables already have organization-scoped unique constraints on `(organization_id, request_id)`; their prior global request-ID unique constraints are absent. |
| `20261201230000_harden_unit_sale_cancellation_replay.sql` | `20261201130746` | Live `private.cancel_unit_sale` already scopes the existing cancellation lookup by organization and rejects retries whose request ID or reason differs. |

Decision:
- These three intended runtime effects are already present in Development; do not apply these files merely to repeat them.
- This is runtime-effect equivalence, not proof of byte-for-byte historical SQL identity. Preserve migration-history provenance and do not repair/mark versions based only on this comparison.
- Inspection was read-only. No database writes, migration repairs, or manual tests were performed.


## Additional Development runtime reconciliation — settlement and reservation replay (2026-12-01)

A fourth read-only comparison reviewed four more branch-only migrations against the applied Development versions and live function/constraint definitions:

| Branch migration file | Applied Development version | Runtime finding |
|---|---|---|
| `20261201170000_strict_payment_replay_payloads.sql` | `20261201125718` | Live investor settlement payout and developer/owner closure payout routines already compare the payment date when explicitly supplied, plus normalized reference number and notes, in addition to allocation/closure, account, amount, and payment type. |
| `20261201180000_scope_unit_reservation_idempotency.sql` | `20261201130053` | Live reservation-deposit and deposit-refund routines already use organization-scoped advisory locks/lookups, compare amount/date/notes and linked IDs, and reject request IDs already used by another financial transaction in the same organization. |
| `20261201200000_harden_owner_capital_closure_payment_replay.sql` | `20261201130315` | Live owner-capital closure payout routine already uses the organization-scoped request lock/lookup and compares closure, account, amount, optional payment date, normalized reference number, and notes. |
| `20261201210000_scope_legacy_request_id_constraints.sql` | `20261201130539` | All five affected tables already have `UNIQUE (organization_id, request_id)` constraints, and their legacy global request-ID unique constraints are absent. |

Decision:
- These four intended runtime effects are already present in Development; do not apply these files merely to repeat them.
- This remains runtime-effect verification, not proof of historical SQL byte identity. Do not mark migration versions repaired based on this inspection.
- Inspection was read-only. No database writes, migration repairs, or manual tests were performed.


## Paymob Development runtime and release-gate review (2026-12-01)

Read-only inspection of Development project `buvaukrdvsxvfynwyoku`, its deployed Edge Functions, branch source, and UI confirmed:

### Runtime security and behavior
- `create-paymob-checkout` is deployed ACTIVE with JWT verification enabled. It requires an authenticated session, an active organization-owner membership, an active EGP plan, and Sandbox credentials. It rejects any `PAYMOB_MODE` other than `test`; absent credentials produce HTTP 503 and do not create a provider checkout.
- `paymob-webhook` is deployed ACTIVE with JWT verification disabled as required for provider callbacks. It independently verifies the Paymob HMAC, checks test/live environment and configured integration ID, validates the payment order, ignores pending/auth-only callbacks, and only treats captured/standalone successful events as payment success. The database processor is EXECUTE-granted only to `service_role`, not `anon` or `authenticated`.
- The webhook's SECURITY DEFINER processor distinguishes a callback replay carrying the original transaction ID from a distinct second successful transaction. The former is recorded as replay; the latter creates a manual-review alert and never extends the paid subscription again.
- `paymob_duplicate_charge_alerts` has RLS enabled, no direct anon/authenticated table grants, and an explicit deny-all policy for both roles. Platform-owner RPC implementations live in `private`; public RPCs are SECURITY INVOKER wrappers. Each private implementation checks authenticated identity and `private.is_platform_owner()`.
- `billing_events` has RLS enabled with SELECT restricted to platform owners. The private project cash opening-balance reversal table also has an explicit deny-all policy for anon/authenticated.
- The manual subscription activation RPC is SECURITY INVOKER publicly and calls a private SECURITY DEFINER implementation with platform-owner authorization and audit logging.

### Branch migration/runtime equivalence
The following seven branch migration files have their intended runtime effects already present in Development under earlier applied migration versions; the comparison used live function definitions, grants, policies, indexes/constraints, and the applied migration ledger:

| Branch file | Applied Development version | Verified effect |
|---|---|---|
| `20261201010000_paymob_duplicate_alert_admin_workflow.sql` | `20261201004048` | Platform-owner duplicate-charge review and refund-evidence workflow |
| `20261201012000_enforce_paymob_refund_confirmation.sql` | `20261201004121` | Refunded status requires provider transaction reference, bounded amount, and confirmation timestamp |
| `20261201014000_harden_paymob_admin_rpc_surface.sql` | `20261201004254` | Private SECURITY DEFINER implementations, invoker wrappers, and fail-closed alert table policy |
| `20261201015000_harden_platform_subscription_activation_rpc.sql` | `20261201004338` | Private owner-guarded manual activation with invoker wrapper |
| `20261201015500_index_paymob_alert_resolver.sql` | `20261201004438` | Resolver foreign-key index exists |
| `20261201016000_distinguish_paymob_callback_replay.sql` | `20261201004439` | Same transaction callback is classified as replay; distinct capture becomes alert |
| `20261201017000_explicitly_deny_client_access_to_private_reversals.sql` | `20261201004621` | Explicit deny-all policy exists on private reversal records |

Decision:
- Do not reapply these seven files solely to repeat runtime behavior already present. This is runtime-effect equivalence, not proof of byte-for-byte historical SQL identity; do not rewrite migration history based only on this review.
- The branch UI currently renders the Paymob payment button disabled with “الدفع عبر Paymob قريبًا” and states no payment order or charge is created. This is consistent with the release gate.
- External Paymob Sandbox credentials and their presence in Supabase secrets were not exposed or verified in this review. No real provider checkout/HMAC callback round-trip was performed. The Edge Functions are deployed but checkout remains unavailable until valid Development test secrets are configured.
- Keep live payments disabled. Do not add Production secrets, enable live mode, or change Production schema/deployment without a separately approved release.
- Inspection was read-only; no migrations, secrets, payments, or database rows were changed.

## Latest Cloudflare preview confirmation — commit b571ef5 (2026-12-01)

- Cloudflare Pages build and deploy completed successfully for `b571ef5f17e892ee70d5ae303c4f85e0f24b286a`.
- Preview URL: https://e2c0fbcd.khaled-finance.pages.dev
- Branch preview: https://commercial-v2.khaled-finance.pages.dev
- GitHub checks for frontend build, general build, migration safety, Workers build, and Cloudflare Pages all completed successfully.
- Preview remains connected to Development Supabase only. This confirms build/deploy status, not full acceptance or Production readiness.


## Preview environment fail-closed guard review (2026-12-01)

- Reviewed `src/lib/commercialSupabase.ts` on `commercial-v2`.
- Supabase client creation requires all three values: URL, anon key, and explicitly configured expected project ref. The project ref parsed from the HTTPS Supabase URL must exactly equal the expected ref; otherwise the client is `null`.
- The Commercial Portal separately requires the actual project ref to equal the approved Development ref `buvaukrdvsxvfynwyoku`; otherwise it renders the environment configuration guard rather than the application.
- This prevents the current preview build from silently connecting to Production even if a wrong project URL is supplied. Environment-specific Pages settings remain the source of the actual injected values; their secret/key values were not exposed.
- Read-only source review only; no environment variables, secrets, or deployments were changed.


## Production trigger-chain tenant isolation findings (read-only, 2026-12-01)

Further read-only inspection of Production project `vfjplrmaduoxhgpcwtsr` expanded the previously recorded tenant-isolation blocker:

- `public.allocate_unit_receipt_to_installments()` is a SECURITY DEFINER AFTER INSERT trigger on `public.unit_sale_receipts`. It allocates receipt value by `sale_id` and locks installments, but contains no explicit `auth.uid()`, organization-membership, or tenant-ownership check. It relies on the invoking insert path and table policy.
- The Production `unit_sale_receipts` INSERT policy validates a global `current_user_role()` of owner/operator and matching sale/transaction/account/project fields, but none of those joins prove that the caller is an active member of the organization owning the sale/project.
- `public.convert_active_reservations_on_unit_sale()` is a SECURITY DEFINER trigger on unit_sales. It checks a global owner/operator role and validates several project/account/amount conditions, but it does not resolve or enforce organization membership for the sale, reservation, unit, accounts, or generated transactions.
- `public.protect_user_profile_role()` is also SECURITY DEFINER and authorizes role changes through the legacy global `current_user_role() = 'owner'` helper rather than an organization-scoped membership check.
- The associated Production tables grant authenticated INSERT/UPDATE/SELECT privileges where listed, while their RLS policies use the same global role resolver. Production base tables still lack `organization_id` columns as recorded in the main Production security audit.

Release decision:
- Treat these trigger paths as part of the Production tenant-isolation remediation, not as isolated trigger patches. A safe forward-only plan must first map each existing row to an organization, then enforce organization membership in the complete call/trigger chain and all linked records.
- Do not patch only these triggers or add organization columns with guessed mappings. Do not apply Dev migrations to Production wholesale.
- Production inspection was read-only. No Production DDL/DML, data changes, or role changes were made.


## Organization-scoped idempotency migration comparison (2026-12-01)

- Branch file `20261201150000_scope_idempotency_keys_by_organization.sql` corresponds to applied Development version `20261201125332`.
- Live Development indexes confirm organization-scoped unique request keys for transactions, settlement payments, project-closure payments, unit-sale receipts/refunds/cancellations, reservation deposits/refunds, project costs, owner-capital movements/closures, and commercial stock movements.
- Live `private.record_and_post_transaction(..., p_request_id)` takes an organization-prefixed advisory lock, checks the full financial payload for an existing request in the active organization, and returns the existing transaction only when the payload matches.
- Live `private.edit_transaction(..., p_request_id)` performs the same organization-scoped retry validation and also checks the replacement transaction payload and audit linkage.
- The intended runtime effect is present; do not reapply this migration merely to repeat it. This remains runtime-effect equivalence, not proof of byte-identical historical SQL. No database writes or migration-history repairs were made.


## Fresh migration ledger reconciliation and legacy baseline scope (2026-12-01)

Fresh comparison of the `commercial-v2` migration directory with both live Supabase ledgers:

| Item | Development | Production |
|---|---:|---:|
| Recorded migrations | 140 | 63 |
| SQL files on branch | 188 | 188 |
| Exact version overlap with branch | 93 | 50 |
| Branch files not recorded by exact version | 95 | 138 |
| Applied versions with no exact branch file | 47 | 13 |

**Correction (2026-12-01):** The earlier table incorrectly reported Development's exact overlap as 140 and applied-only count as 0. A fresh set comparison of all 188 branch filenames against the 140 Development ledger entries gives 93 exact matches, 95 branch-only filenames, and 47 applied-only ledger versions. Production's comparison remains 50 exact matches, 138 branch-only filenames, and 13 applied-only versions.

- Development has 95 branch SQL files whose version prefixes are not recorded in its ledger, and 47 recorded Development versions whose exact SQL file is not present on the branch. The 15 recent runtime-equivalent cases documented above are only a subset; the remaining mismatches still require careful semantic mapping.
- Production's 13 applied versions with no exact branch source are the previously documented unrecoverable 2026-11-23 real-estate migrations. They are absent from both the current branch and current `main` history; do not recreate them from names or current objects.
- Development includes a legacy schema snapshot sequence at versions `20261123151857` through `20261123152359`: table, FK, index, function, view baselines and a verification block. The verification block asserts 28 legacy public tables, at least 46 public functions, 20 non-internal triggers, and five views. The baseline function files explicitly identify themselves as production-derived schema/function definitions and contain SECURITY DEFINER routines.
- This confirms the Development baseline is a schema snapshot, not a safe substitute for replaying every historical migration and not proof that every older branch-only migration's business behavior is present. Later tenant/security migrations must be assessed independently against the live catalog.
- No migration was applied, marked repaired, or deleted. Both ledgers and all financial/unit rows remain unchanged by this review.

### Reconciliation decision
1. Keep the 95 Development-unrecorded files and 47 applied-only ledger entries as explicit drift until each is mapped by SQL semantics or covered by an approved baseline strategy.
2. Do not apply the 95 files in bulk; many pre-baseline files may overlap with snapshot-era schema, but this must be demonstrated file-by-file.
3. Do not mark the 13 Production versions as repaired or apply any branch migrations to Production.
4. A Production cutover remains blocked on source/backup recovery, tenant ownership mapping, and a Production-specific forward-only migration plan.


## Additional Development SECURITY DEFINER and foreign-key index review (2026-12-01)

Read-only catalog review of Development project `buvaukrdvsxvfynwyoku`:

- Every currently installed SECURITY DEFINER routine in `public` and `private` has an explicit function-level `search_path` setting. The review included trigger functions, transaction posting/edit/cancel/reversal, settlement, real-estate, organization, subscription, and Paymob routines.
- `anon` and `authenticated` do not have CREATE on either `public` or `private`. Authenticated has USAGE on `private` (anon does not), while both have USAGE on `public`. USAGE is required for policies/helpers that reference private routines and does not grant object creation.
- No foreign-key constraint in the Development public schema was found without a matching valid/ready leading index on its referencing columns.
- These checks do not prove every function's authorization logic correct, and a fixed search_path alone does not replace organization-scoped authorization. Production remains materially different and has the previously documented global-role/tenant-isolation blockers.
- No schema, grants, rows, or migrations were changed.


## Additional Development subscription-entitlement migration reconciliation (2026-12-01)

Read-only comparison of five further same-slug migration candidates against the live Development catalog and subscription data:

| Applied Development version | Branch candidate | Runtime evidence |
|---|---|---|
| `20261129112208` | `20261129133000_configure_paid_tiers_and_enforce_plan_limits.sql` | Six paid monthly/yearly plan codes exist with matching EGP price/feature/limit structure; old generic monthly/yearly plans are inactive. Live SECURITY DEFINER guards exist for project limits, member limits, invitation limits, and investment transactions. |
| `20261129112321` | `20261129134500_allow_trial_owner_bootstrap_before_subscription.sql` | Live `private.enforce_member_plan_limit()` contains the one-time first organization-owner bootstrap exception only when no subscription and no existing organization member exist; subsequent active members still require an entitled subscription and obey the configured limit. |
| `20261129112638` | `20261129140002_set_three_users_for_all_subscription_tiers.sql` | All six active paid monthly/yearly plans currently store `limits.users = 3`; the older inactive generic plans are not included. |
| `20261129112749` | `20261129140001_run_project_plan_guard_after_tenant_assignment.sql` | Live project plan guard is attached as `zz_enforce_project_plan_entitlements`, so it runs after the tenant-assignment trigger by name ordering; it validates the resolved organization, subscription, real-estate entitlement, and project count. |
| `20261129113135` | `20261129141000_enforce_investment_and_real_estate_plan_features.sql` | Live investment entitlement guard is attached to agreements and project settlements; real-estate entitlement guard is attached to units, sales, reservations, installments, receipts, installment allocations, and reservation-deposit workflows. |

The live function definitions and trigger catalog match the intended behaviors in these five candidate files. The Development subscription plan rows also match the later three-user limit change. This confirms current runtime-effect equivalence for these five additional candidates; it does not establish byte-identical historical SQL or authorize migration-history repair/renaming.

Inspection was read-only. No subscription plans, functions, triggers, migrations, user records, or financial rows were changed. No manual tests were run.


## Additional Development account and project-closure migration reconciliation (2026-12-01)

Read-only runtime checks for four further same-slug candidates:

| Applied Development version | Branch candidate | Live Development evidence |
|---|---|---|
| `20261125032844` | `20261125033100_harden_automatic_project_closure_rpc_grants.sql` | Both public and private `close_project_with_automatic_payouts(...)` routines exist and EXECUTE is granted to authenticated, consistent with the intended explicit grant surface. |
| `20261125033900` | `20261125041002_allow_owner_delete_unused_archived_accounts.sql` | The exact tenant-scoped DELETE policy exists on accounts: active organization owner only, archived account only, and zero opening balance only. |
| `20261125035131` | `20261125034600_scope_account_purge_preview_to_tenant.sql` | Private account-purge preview routine exists, and both public/private wrappers are EXECUTE-granted to authenticated. The candidate implementation is read-only and scopes account and ledger-reference inspection to the resolved organization where tenant columns exist. |
| `20261125040747` | `20261125041001_add_owner_safe_opening_balance_reversal.sql` | Private reversal ledger table and private reversal routine exist; public/private entry points are EXECUTE-granted to authenticated. The private reversal table is not client-exposed; routine-level owner and tenant checks are present in the branch candidate. |

These checks establish the presence of the expected objects, policy predicates, and RPC grant surface in Development. For the opening-balance reversal, object/grant presence alone does not prove every historical predicate is byte-identical; treat this as runtime-object corroboration, not historical SQL identity. No function, policy, table, grant, ledger entry, or financial row was changed. No manual tests were run.


## Additional applied-only migration mappings with different branch slugs (2026-12-01)

Two of the five applied-only Development versions without a same-slug filename now have a differently named branch candidate with corroborating live state:

| Applied Development version | Applied name | Branch candidate | Live Development evidence |
|---|---|---|---|
| `20261125123757` | `grant_authenticated_account_delete_with_rls` | `20261125153000_grant_authenticated_delete_on_accounts.sql` | `authenticated` has table-level DELETE on `public.accounts`; the separate existing RLS policy limits rows to archived, zero-opening-balance accounts in the active organization and organization-owner role. `anon` has no DELETE grant. |
| `20261201004621` | `explicit_private_reversal_deny_policy` | `20261201017000_explicitly_deny_client_access_to_private_reversals.sql` | The exact deny-all policy exists on `private.project_cash_opening_balance_reversals` for both anon and authenticated, with USING and WITH CHECK both false. |

This reduces the unresolved no-same-slug source-recovery set to three entries: two historical inventory-access migrations intentionally excluded because the Mizan Doc scope retires commercial inventory, and `20261201160124 restrict_direct_financial_org_lookup`, whose runtime behavior is already corroborated elsewhere in this report but whose original migration source remains unavailable. These mappings are runtime corroboration only; no historical SQL file was recreated or migration version repaired.

The live account DELETE privilege and RLS policy, and the private reversal deny policy, were inspected read-only. No grants, policies, tables, migrations, or records were changed.


## Additional Development shared-party profile migration reconciliation (2026-12-01)

- Applied Development version `20261128130931 add_commercial_customer_supplier_profiles` maps to branch candidate `20261128130000_add_commercial_customer_supplier_profiles.sql`.
- Read-only catalog inspection confirms `public.people` has `party_type` (NOT NULL, default `general`), `email`, `address`, and `tax_number`; the `people_party_type_check` constraint allows `general/customer/supplier/both`; and `people_org_party_active_idx` indexes `(organization_id, party_type, is_active, full_name)`.
- The shared `people` table is retained as required by Mizan Doc scope. This profile capability does not authorize bringing back a separate commercial inventory/customer-supplier ERP module.
- This confirms the expected current schema effect, not byte-identical historical SQL. No rows, columns, constraints, indexes, or migration records were changed.
