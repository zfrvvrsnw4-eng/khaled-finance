# Production RPC and trigger-function inventory

Generated read-only from production on 2026-11-23. Function bodies are intentionally not duplicated here; the production schema type snapshot and migration history remain the source references.

- Public functions: 46.
- SECURITY DEFINER: 21.
- SECURITY INVOKER: 25.

| Function | Arguments | Security | Search path/config |
|---|---|---|---|
| `allocate_unit_receipt_to_installments` | `—` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `approve_project_settlement` | `p_settlement_id uuid` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `can_prepare_settlement` | `p_settlement_id uuid` | SECURITY INVOKER | `search_path=public, pg_temp` |
| `cancel_transaction` | `p_transaction_id uuid, p_reason text` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `close_project_after_reconciliation` | `p_project_id uuid, p_final_settlement_id uuid, p_closing_date date, p_notes text` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `convert_active_reservations_on_unit_sale` | `—` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `create_account_with_opening_balance` | `p_account_name text, p_account_type text, p_project_id uuid, p_owner_person_id uuid, p_currency text, p_opening_amount numeric, p_account_category text` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `create_unit_installment_schedule` | `p_sale_id uuid, p_installment_count integer, p_first_due_date date` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `current_user_role` | `—` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `edit_transaction` | `p_transaction_id uuid, p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_reason text, p_request_id uuid` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `get_party_loss_balance` | `p_project_id uuid, p_party_type text, p_person_id uuid` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `get_party_opening_loss` | `p_project_id uuid, p_party_type text, p_person_id uuid, p_period_start date` | SECURITY INVOKER | `search_path=public, pg_temp` |
| `get_project_financial_result` | `p_project_id uuid, p_period_start date, p_period_end date` | SECURITY INVOKER | `search_path=public, pg_temp` |
| `guard_unit_sale_lifecycle` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `post_journal_entry` | `p_entry_id uuid` | SECURITY DEFINER | `search_path=public, pg_temp` |
| `prepare_project_settlement` | `p_settlement_id uuid` | SECURITY INVOKER | `search_path=public, pg_temp` |
| `prepare_project_settlement_v2` | `p_settlement_id uuid` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `prevent_overlapping_project_settlements` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `prevent_unsettled_unit_reservation_transition` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `protect_account_identity_after_posting` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `protect_approved_loss_recovery_link` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `protect_linked_loss_ledger` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `protect_posted_journal_entry` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `protect_posted_journal_lines` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `protect_user_profile_role` | `—` | SECURITY DEFINER | `search_path=public, pg_temp` |
| `record_and_post_transaction` | `p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid` | SECURITY DEFINER | `search_path=public, pg_temp` |
| `record_and_post_transaction` | `p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_request_id uuid` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `record_investor_settlement_payment` | `p_allocation_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `record_project_cost` | `p_project_id uuid, p_cost_type text, p_amount numeric, p_cost_date timestamp with time zone, p_description text, p_account_id uuid, p_request_id uuid` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `record_project_owner_closure_payment` | `p_closure_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `record_unit_reservation_deposit` | `p_reservation_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_notes text, p_request_id uuid` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `record_unit_reservation_deposit_refund` | `p_deposit_id uuid, p_account_id uuid, p_amount numeric, p_refund_date timestamp with time zone, p_notes text, p_request_id uuid` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `record_unit_sale_receipt` | `p_sale_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `reverse_investor_settlement_payment` | `p_payment_id uuid, p_reason text` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `reverse_project_owner_closure_payment` | `p_payment_id uuid, p_reason text` | SECURITY DEFINER | `search_path=pg_catalog, public, pg_temp` |
| `reverse_transaction_journal` | `p_transaction_id uuid, p_reason text` | SECURITY DEFINER | `search_path=public, pg_temp` |
| `rls_auto_enable` | `—` | SECURITY DEFINER | `search_path=pg_catalog` |
| `set_account_normal_balance` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `sync_project_unit_sale_status` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `sync_unit_reservation_status` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `validate_party_loss_recovery_link` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `validate_recovery_total` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `validate_settlement_recoveries` | `—` | SECURITY INVOKER | `search_path=public, pg_temp` |
| `validate_unit_installment_allocation` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `validate_unit_installment_amount` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |
| `validate_unit_sale_receipt` | `—` | SECURITY INVOKER | `search_path=pg_catalog, public, pg_temp` |

## Tenant authorization review gate

Every callable financial RPC and trigger function must be reviewed for:

1. Organization resolution from a trusted parent record, never client-supplied organization identifiers alone.
2. Same-organization validation for every referenced project, person, account, transaction, journal entry, settlement, unit, sale, receipt, and payment.
3. `auth.uid()` validation and explicit permission checks; the current global `user_profiles.role` model cannot be reused as a tenant role.
4. Fixed `search_path`, minimal `EXECUTE` grants, and explicit reasoning for each `SECURITY DEFINER` function.
5. Atomicity, idempotency, row locks, double-entry balancing, audit events, and compensating reversal entries.
6. Regression tests against two organizations using both direct table access and every RPC signature.

## High-risk functional groups

- Core ledger: `record_and_post_transaction` (two overloads), `edit_transaction`, `cancel_transaction`, `reverse_transaction_journal`, `post_journal_entry`.
- Investor settlement: `prepare_project_settlement_v2`, `approve_project_settlement`, `record_investor_settlement_payment`, `reverse_investor_settlement_payment`.
- Project closure: `close_project_after_reconciliation`, `record_project_owner_closure_payment`, `reverse_project_owner_closure_payment`.
- Real-estate receipts/deposits: `record_unit_reservation_deposit`, `record_unit_reservation_deposit_refund`, `record_unit_sale_receipt`, `create_unit_installment_schedule`, plus their triggers.

Do not expose the existing financial app to SaaS customers until these functions have tenant-aware authorization and all cross-tenant abuse tests pass.