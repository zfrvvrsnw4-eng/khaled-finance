# Production constraints inventory

Generated read-only from production schema on 2026-11-23. No row data included.

| Table | PK | FKs | Unique | Checks |
|---|---|---:|---:|---:|
| `accounts` | accounts_pkey | 2 | 0 | 6 |
| `agreements` | agreements_pkey | 2 | 0 | 5 |
| `audit_logs` | audit_logs_pkey | 1 | 0 | 0 |
| `journal_entries` | journal_entries_pkey | 1 | 1 | 1 |
| `journal_lines` | journal_lines_pkey | 2 | 0 | 3 |
| `party_loss_ledger` | party_loss_ledger_pkey | 3 | 0 | 4 |
| `party_loss_recovery_links` | party_loss_recovery_links_pkey | 2 | 1 | 2 |
| `people` | people_pkey | 0 | 0 | 0 |
| `project_closure_payments` | project_closure_payments_pkey | 6 | 1 | 2 |
| `project_closures` | project_closures_pkey | 3 | 1 | 2 |
| `project_cost_entries` | project_cost_entries_pkey | 3 | 2 | 2 |
| `project_settlements` | project_settlements_pkey | 2 | 1 | 2 |
| `project_units` | project_units_pkey | 1 | 1 | 3 |
| `projects` | projects_pkey | 0 | 0 | 4 |
| `settlement_agreement_snapshots` | settlement_agreement_snapshots_pkey | 3 | 1 | 4 |
| `settlement_allocations` | settlement_allocations_pkey | 2 | 1 | 11 |
| `settlement_payments` | settlement_payments_pkey | 6 | 0 | 3 |
| `transaction_audit_log` | transaction_audit_log_pkey | 1 | 0 | 1 |
| `transactions` | transactions_pkey | 6 | 0 | 3 |
| `unit_installment_allocations` | unit_installment_allocations_pkey | 2 | 1 | 1 |
| `unit_installments` | unit_installments_pkey | 1 | 1 | 2 |
| `unit_reservation_deposit_applications` | unit_reservation_deposit_applications_pkey | 4 | 3 | 1 |
| `unit_reservation_deposit_refunds` | unit_reservation_deposit_refunds_pkey | 3 | 2 | 1 |
| `unit_reservation_deposits` | unit_reservation_deposits_pkey | 4 | 2 | 1 |
| `unit_reservations` | unit_reservations_pkey | 1 | 0 | 3 |
| `unit_sale_receipts` | unit_sale_receipts_pkey | 3 | 2 | 2 |
| `unit_sales` | unit_sales_pkey | 1 | 1 | 2 |
| `user_profiles` | user_profiles_pkey | 1 | 0 | 1 |

## Foreign-key definitions

### `accounts`
- `accounts_owner_person_id_fkey`: `FOREIGN KEY (owner_person_id) REFERENCES people(id)`
- `accounts_project_id_fkey`: `FOREIGN KEY (project_id) REFERENCES projects(id)`

### `agreements`
- `agreements_person_id_fkey`: `FOREIGN KEY (person_id) REFERENCES people(id)`
- `agreements_project_id_fkey`: `FOREIGN KEY (project_id) REFERENCES projects(id)`

### `audit_logs`
- `audit_logs_user_id_fkey`: `FOREIGN KEY (user_id) REFERENCES auth.users(id)`

### `journal_entries`
- `journal_entries_transaction_id_fkey`: `FOREIGN KEY (transaction_id) REFERENCES transactions(id)`

### `journal_lines`
- `journal_lines_account_id_fkey`: `FOREIGN KEY (account_id) REFERENCES accounts(id)`
- `journal_lines_journal_entry_id_fkey`: `FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id)`

### `party_loss_ledger`
- `party_loss_ledger_person_id_fkey`: `FOREIGN KEY (person_id) REFERENCES people(id)`
- `party_loss_ledger_project_id_fkey`: `FOREIGN KEY (project_id) REFERENCES projects(id)`
- `party_loss_ledger_settlement_id_fkey`: `FOREIGN KEY (settlement_id) REFERENCES project_settlements(id)`

### `party_loss_recovery_links`
- `party_loss_recovery_links_original_loss_entry_id_fkey`: `FOREIGN KEY (original_loss_entry_id) REFERENCES party_loss_ledger(id)`
- `party_loss_recovery_links_recovery_entry_id_fkey`: `FOREIGN KEY (recovery_entry_id) REFERENCES party_loss_ledger(id)`

### `project_closure_payments`
- `project_closure_payments_account_id_fkey`: `FOREIGN KEY (account_id) REFERENCES accounts(id)`
- `project_closure_payments_closure_id_fkey`: `FOREIGN KEY (closure_id) REFERENCES project_closures(id)`
- `project_closure_payments_journal_entry_id_fkey`: `FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id)`
- `project_closure_payments_reversal_journal_entry_id_fkey`: `FOREIGN KEY (reversal_journal_entry_id) REFERENCES journal_entries(id)`
- `project_closure_payments_reversed_by_fkey`: `FOREIGN KEY (reversed_by) REFERENCES auth.users(id)`
- `project_closure_payments_transaction_id_fkey`: `FOREIGN KEY (transaction_id) REFERENCES transactions(id)`

### `project_closures`
- `project_closures_closed_by_fkey`: `FOREIGN KEY (closed_by) REFERENCES auth.users(id)`
- `project_closures_final_settlement_id_fkey`: `FOREIGN KEY (final_settlement_id) REFERENCES project_settlements(id)`
- `project_closures_project_id_fkey`: `FOREIGN KEY (project_id) REFERENCES projects(id)`

### `project_cost_entries`
- `project_cost_entries_account_id_fkey`: `FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT`
- `project_cost_entries_project_id_fkey`: `FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE RESTRICT`
- `project_cost_entries_transaction_id_fkey`: `FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT`

### `project_settlements`
- `project_settlements_approved_by_fkey`: `FOREIGN KEY (approved_by) REFERENCES auth.users(id)`
- `project_settlements_project_id_fkey`: `FOREIGN KEY (project_id) REFERENCES projects(id)`

### `project_units`
- `project_units_project_id_fkey`: `FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE RESTRICT`

### `settlement_agreement_snapshots`
- `settlement_agreement_snapshots_original_agreement_id_fkey`: `FOREIGN KEY (original_agreement_id) REFERENCES agreements(id)`
- `settlement_agreement_snapshots_person_id_fkey`: `FOREIGN KEY (person_id) REFERENCES people(id)`
- `settlement_agreement_snapshots_settlement_id_fkey`: `FOREIGN KEY (settlement_id) REFERENCES project_settlements(id)`

### `settlement_allocations`
- `settlement_allocations_person_id_fkey`: `FOREIGN KEY (person_id) REFERENCES people(id)`
- `settlement_allocations_settlement_id_fkey`: `FOREIGN KEY (settlement_id) REFERENCES project_settlements(id)`

### `settlement_payments`
- `settlement_payments_account_id_fkey`: `FOREIGN KEY (account_id) REFERENCES accounts(id)`
- `settlement_payments_allocation_id_fkey`: `FOREIGN KEY (allocation_id) REFERENCES settlement_allocations(id)`
- `settlement_payments_journal_entry_id_fkey`: `FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id)`
- `settlement_payments_reversal_entry_fkey`: `FOREIGN KEY (reversal_journal_entry_id) REFERENCES journal_entries(id)`
- `settlement_payments_reversed_by_fkey`: `FOREIGN KEY (reversed_by) REFERENCES auth.users(id)`
- `settlement_payments_transaction_id_fkey`: `FOREIGN KEY (transaction_id) REFERENCES transactions(id)`

### `transaction_audit_log`
- `transaction_audit_log_performed_by_fkey`: `FOREIGN KEY (performed_by) REFERENCES auth.users(id)`

### `transactions`
- `transactions_from_account_id_fkey`: `FOREIGN KEY (from_account_id) REFERENCES accounts(id)`
- `transactions_person_id_fkey`: `FOREIGN KEY (person_id) REFERENCES people(id)`
- `transactions_project_id_fkey`: `FOREIGN KEY (project_id) REFERENCES projects(id)`
- `transactions_replaced_by_fkey`: `FOREIGN KEY (replaced_by_transaction_id) REFERENCES transactions(id)`
- `transactions_reversal_entry_fkey`: `FOREIGN KEY (reversal_journal_entry_id) REFERENCES journal_entries(id)`
- `transactions_to_account_id_fkey`: `FOREIGN KEY (to_account_id) REFERENCES accounts(id)`

### `unit_installment_allocations`
- `unit_installment_allocations_installment_id_fkey`: `FOREIGN KEY (installment_id) REFERENCES unit_installments(id) ON DELETE RESTRICT`
- `unit_installment_allocations_receipt_id_fkey`: `FOREIGN KEY (receipt_id) REFERENCES unit_sale_receipts(id) ON DELETE RESTRICT`

### `unit_installments`
- `unit_installments_sale_id_fkey`: `FOREIGN KEY (sale_id) REFERENCES unit_sales(id) ON DELETE RESTRICT`

### `unit_reservation_deposit_applications`
- `unit_reservation_deposit_applications_deposit_id_fkey`: `FOREIGN KEY (deposit_id) REFERENCES unit_reservation_deposits(id) ON DELETE RESTRICT`
- `unit_reservation_deposit_applications_receipt_id_fkey`: `FOREIGN KEY (receipt_id) REFERENCES unit_sale_receipts(id) ON DELETE RESTRICT`
- `unit_reservation_deposit_applications_sale_id_fkey`: `FOREIGN KEY (sale_id) REFERENCES unit_sales(id) ON DELETE RESTRICT`
- `unit_reservation_deposit_applications_transaction_id_fkey`: `FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT`

### `unit_reservation_deposit_refunds`
- `unit_reservation_deposit_refunds_account_id_fkey`: `FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT`
- `unit_reservation_deposit_refunds_deposit_id_fkey`: `FOREIGN KEY (deposit_id) REFERENCES unit_reservation_deposits(id) ON DELETE RESTRICT`
- `unit_reservation_deposit_refunds_transaction_id_fkey`: `FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT`

### `unit_reservation_deposits`
- `unit_reservation_deposits_account_id_fkey`: `FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT`
- `unit_reservation_deposits_liability_account_id_fkey`: `FOREIGN KEY (liability_account_id) REFERENCES accounts(id) ON DELETE RESTRICT`
- `unit_reservation_deposits_reservation_id_fkey`: `FOREIGN KEY (reservation_id) REFERENCES unit_reservations(id) ON DELETE RESTRICT`
- `unit_reservation_deposits_transaction_id_fkey`: `FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT`

### `unit_reservations`
- `unit_reservations_unit_id_fkey`: `FOREIGN KEY (unit_id) REFERENCES project_units(id) ON DELETE RESTRICT`

### `unit_sale_receipts`
- `unit_sale_receipts_account_id_fkey`: `FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT`
- `unit_sale_receipts_sale_id_fkey`: `FOREIGN KEY (sale_id) REFERENCES unit_sales(id) ON DELETE RESTRICT`
- `unit_sale_receipts_transaction_id_fkey`: `FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT`

### `unit_sales`
- `unit_sales_unit_id_fkey`: `FOREIGN KEY (unit_id) REFERENCES project_units(id) ON DELETE RESTRICT`

### `user_profiles`
- `user_profiles_user_id_fkey`: `FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE`

## Tenant migration implications

- Existing foreign keys reference globally unique UUIDs but do not prove organization ownership. Tenant-safe migrations must add organization-aware composite keys after parent backfill and reconciliation.
- Multiple-parent child tables must validate all parent organization IDs before the new composite constraints are added.
- Keep existing primary keys and unique business constraints intact; extend tenant-scoped unique keys with organization_id where necessary.
- Do not apply any production changes from this inventory.