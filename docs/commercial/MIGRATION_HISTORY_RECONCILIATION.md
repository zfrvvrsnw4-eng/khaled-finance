# Migration history reconciliation — release blocker

**Reviewed:** 2026-11-23  
**Scope:** read-only comparison of the production and isolated development Supabase migration ledgers against `commercial-v2`. No database was modified.

## Observed state

- Production project `vfjplrmaduoxhgpcwtsr`: 63 applied migration versions.
- Development project `buvaukrdvsxvfynwyoku`: 43 applied migration versions.
- Repository branch `commercial-v2`: 93 SQL migration files.
- All 43 development-applied versions are represented in the branch migration directory.
- Thirteen versions applied in production are not represented by a matching file in either `main` or `commercial-v2`.

## Production-applied versions missing from the repository

| Version | Recorded migration name |
|---|---|
| `20261123000720` | `block_arabic_test_accounts_in_payouts` |
| `20261123001215` | `add_real_estate_units_and_sales` |
| `20261123001232` | `secure_unit_receipt_insert_and_fix_sales_summary` |
| `20261123001253` | `add_real_estate_cost_classification` |
| `20261123001308` | `atomic_project_cost_recording` |
| `20261123001537` | `link_real_estate_receipts_and_costs_to_chart_of_accounts` |
| `20261123001547` | `synchronize_unit_status_with_sale_contract` |
| `20261123001639` | `restrict_real_estate_records_to_active_projects` |
| `20261123001801` | `grant_real_estate_unit_and_sale_operations` |
| `20261123001901` | `add_real_estate_projected_and_collected_profit` |
| `20261123002012` | `guard_unit_sale_receipts_against_overcollection` |
| `20261123002110` | `require_real_estate_units_settled_before_project_closure` |
| `20261123002130` | `add_unit_installment_schedule_and_receipt_allocations` |

The version/name pairs above come from the production migration ledger. The original SQL bodies were not found in the current `main` or `commercial-v2` directory or in the repository's GitHub path history during this review.

## Why this blocks release

1. The repository is not an exact record of every migration version already applied to production.
2. The development project was reconstructed from a schema-only baseline and does not share production's exact migration ledger. A green development schema test does not prove that the production migration sequence is safe.
3. The branch's README explicitly states that the migration directory is currently an incremental history, not a complete, independently reproducible Supabase bootstrap. A brand-new project cannot yet be assumed to provision successfully from these files alone.
4. Do not create guessed SQL or empty placeholder migrations for the missing versions. Do not mark migrations applied, repair migration history, or run `db push` against production as a shortcut.

## Required safe resolution

1. Recover the exact original SQL for all 13 versions from a trusted backup, archived deployment artifact, or another authoritative source.
2. Compare each recovered migration with the current production schema and the schema-only development baseline. Identify which changes are already represented by the baseline and which later migrations depend on them.
3. Build a clean, reproducible migration chain for a disposable Supabase project. Verify that it creates the expected schema and functions without replaying changes twice.
4. Rehearse the production migration-ledger reconciliation on a restored copy of production, with a verified backup and rollback plan. Keep all financial rows unchanged during the rehearsal.
5. Re-run the full accounting, tenant-isolation, role, and real-estate regression suites; compare row counts and financial balances before and after.
6. Only after review and explicit approval may a separately planned production migration be considered.

## Safety status

- This review used read-only migration-list queries against production.
- No production migration, SQL write, data backfill, or deployment was performed.
- PR #1 must remain a draft until this blocker and the other release gates are closed.


## Read-only migration inventory check — 2026-11-24

A fresh read-only comparison was performed against the Production project's migration history and the SQL files present in both repository branches. No Production writes, migrations, schema changes, or data changes were performed.

- Production migration history contains **63 applied versions**.
- The `commercial-v2` branch contains **101 migration SQL files**.
- The `main` branch contains **50 migration SQL files**.
- The following **13 Production-applied versions are absent from both branches** (their authoritative original SQL is not present in the repository):

| Version | Recorded migration name |
|---|---|
| `20261123000720` | `block_arabic_test_accounts_in_payouts` |
| `20261123001215` | `add_real_estate_units_and_sales` |
| `20261123001232` | `secure_unit_receipt_insert_and_fix_sales_summary` |
| `20261123001253` | `add_real_estate_cost_classification` |
| `20261123001308` | `atomic_project_cost_recording` |
| `20261123001537` | `link_real_estate_receipts_and_costs_to_chart_of_accounts` |
| `20261123001547` | `synchronize_unit_status_with_sale_contract` |
| `20261123001639` | `restrict_real_estate_records_to_active_projects` |
| `20261123001801` | `grant_real_estate_unit_and_sale_operations` |
| `20261123001901` | `add_real_estate_projected_and_collected_profit` |
| `20261123002012` | `guard_unit_sale_receipts_against_overcollection` |
| `20261123002110` | `require_real_estate_units_settled_before_project_closure` |
| `20261123002130` | `add_unit_installment_schedule_and_receipt_allocations` |

**Required safe resolution:** recover the exact SQL from a trusted backup, source-control archive, or Supabase migration artifact; verify each recovered file against the live Production schema and function/policy definitions; then rehearse the complete ordered history on a restored isolated copy. Do not reconstruct from migration names, create placeholder migrations, run `db push`, or alter Production's migration history to make the versions appear reconciled.


## Current verification superseding earlier inventory — 2026-12-01

A fresh read-only check confirms:
- Production applied migrations: **63**.
- Development applied migrations: **119**.
- Current `commercial-v2` migration SQL files: **170**.
- Migration filename scan: **no duplicate version prefixes**.
- The same 13 Production-applied versions listed above remain absent from the current branch. Their exact original SQL is still not recovered.

The Development project has progressed substantially since the historical 43-migration snapshot in the original review. This does not resolve Production's missing migration source history. Do not infer equivalence from the larger Development count or apply all 170 files to Production. Preserve the exact Production schema and recover the 13 authoritative migration bodies before designing a production-specific forward-only chain. All checks were read-only.
