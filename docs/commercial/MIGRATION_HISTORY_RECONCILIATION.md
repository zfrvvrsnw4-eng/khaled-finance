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


## Branch-vs-live Development queue reconciliation — 2026-12-01 16:56 UTC

A further read-only comparison of the current `commercial-v2` migration directory against the latest Development migration ledger identified a queue that must be resolved before any more migrations are applied.

- Live Development migration history still ends at `20261201162511` (119 applied versions).
- The current branch contains 170 SQL migration files.
- There are **17 branch migration files with versions later than the live Development head**. These are repository files only; this review does not claim they are applied to Development.
- The 17 pending files include two different files with the same version prefix, `20261201290000`:
  - `20261201290000_grant_authenticated_stock_movement_rpc.sql`
  - `20261201290000_reactivate_investor_payable_after_payout_reversal.sql`
- Supabase migration versions must be unique. This duplicate prefix is a release blocker and must be resolved before applying the pending queue to any environment. Because neither file is recorded as applied in the current Development ledger, the version can be corrected on the branch after confirming the live ledger once more; do not rewrite an already-applied migration.
- The pending queue also contains an apparent access-policy reversal: `20261201300000_restore_commercial_inventory_authenticated_access.sql` restores client access, while the later `20261201320000_retire_commercial_inventory_client_access.sql` revokes it again. The final approved Mizan Doc scope retires general commercial inventory. Review whether the restore migration is still needed as historical sequencing or should be removed/squashed before the queue is applied; do not apply an intermediate migration that temporarily restores retired product access.
- The pending queue includes changes to idempotency/replay guards, payout reversal, unit-sale cancellation, transaction editing, stock movement, and people updates. Each must be reviewed against current function signatures and the actual app callers before being applied. The owner's instruction to continue without additional manual tests is not permission to apply unreviewed database migrations.

### Immediate safe sequence

1. Keep all 17 pending files unapplied while reviewing them.
2. Resolve the duplicate `20261201290000` version prefix before any Supabase migration command.
3. Decide the final intended commercial-inventory access state and remove conflicting intermediate access changes if no longer needed.
4. Confirm each pending migration is still needed by the current app and approved product scope.
5. Apply to Development only in a controlled batch after the migration queue is deterministic; do not run against Production.
6. Update this ledger with the exact applied version after each approved Development batch.

No database writes or manual tests were performed for this addendum.


### Follow-up correction — duplicate version fixed on branch (2026-12-01 16:58 UTC)

- The duplicate version prefix was corrected on `commercial-v2`: the investor-payable reactivation migration is now named `20261201290100_reactivate_investor_payable_after_payout_reversal.sql`. The old duplicate filename was removed from the branch.
- A fresh directory scan now finds **190 migration SQL files and zero duplicate 14-digit version prefixes**.
- The live Development migration ledger was not changed; it still ends at `20261201162511`. The 17 files with later versions remain pending and unapplied.
- The conflicting commercial inventory restore/retire sequence remains under review. No migration in the pending queue was applied as part of this correction.
- No database writes and no manual tests were performed.


### Product-scope cleanup of pending migrations — 2026-12-01 17:02 UTC

The two pending migrations that temporarily restored client access to retired commercial inventory have been removed from the branch because they were not present in the live Development migration ledger and conflict with the approved Mizan Doc scope:
- `20261201290000_grant_authenticated_stock_movement_rpc.sql`
- `20261201300000_restore_commercial_inventory_authenticated_access.sql`

The later `20261201320000_retire_commercial_inventory_client_access.sql` remains as the single final access-retirement migration. Historical commercial tables and records remain preserved; only client privileges/RPC execution are retired when that migration is eventually applied to Development.

The live Development ledger remains unchanged at `20261201162511`. No migrations were applied, and no manual tests were run. The remaining pending queue still requires review before application.


## Superseding migration-history correction — 2026-12-01

A fresh exact comparison of all branch migration filenames against the live Development migration ledger supersedes any earlier note that described only 15 pending migrations or compared only timestamps.

- Branch: 188 SQL migration files.
- Development ledger: 140 applied versions.
- Exact version matches: 93.
- Branch files not recorded as applied: 95.
- Applied Development versions missing from the branch: 47.
- Duplicate 14-digit version prefixes in branch: 0.

This is substantial history divergence, not a simple pending tail. **No migration application, migration repair, or bulk replay is safe until every one of the 95 branch-only and 47 applied-only versions is reconciled by exact version and intent.** See `docs/commercial/DEVELOPMENT_MIGRATION_HISTORY_AUDIT_2026-12-01.md` for the full version lists and recovery sequence.

No Supabase database writes or manual tests were performed during this audit. Production remains untouched.
