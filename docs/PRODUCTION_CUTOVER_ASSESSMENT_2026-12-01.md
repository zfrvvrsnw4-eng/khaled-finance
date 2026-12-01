# Production cutover assessment — 2026-12-01

Status: **HOLD — documentation and read-only assessment only. No Production changes were made.**

## Environments

- Repository: `zfrvvrsnw4-eng/khaled-finance`
- Branch reviewed: `commercial-v2`
- Development Supabase project: `buvaukrdvsxvfynwyoku`
- Production Supabase project: `vfjplrmaduoxhgpcwtsr`

Do not run the Development migration history against Production. Do not merge/deploy the commercial client to Production until the database and authorization cutover has been rehearsed against a restorable Production clone and explicitly approved.

## Live catalog comparison

| Catalog item | Development | Production |
|---|---:|---:|
| Public base tables | 50 | 28 |
| Recorded migrations | 119 | 63 |
| Base tables with `organization_id` | 45 | 0 |
| Public views | 6 | 5 |
| RLS-enabled public base tables | 50 | 28 |

Development's 45 tenant-scoped base tables divide into:
- 27 existing Production tables requiring an in-place tenant-column/backfill/constraint/RLS upgrade.
- 18 new tenant-scoped tables that do not exist in Production and require separately reviewed create-table migrations.
- Development also has the `commercial_stock_balances` view with an `organization_id` output; it is a view, not a base table.

The four Development base tables without `organization_id` are control-plane tables: `organizations`, `platform_admins`, `platform_audit_logs`, and `subscription_plans`. (The existing legacy `user_profiles` table remains a separate identity bridge.)

Production has no public table missing from Development's current base-table list. This does not mean the data sets are interchangeable: Production is the authoritative source for its own historical financial records.

## Production ledger snapshot

Read-only results at assessment time:

| Table / check | Result |
|---|---:|
| Accounts | 7 |
| Projects | 4 |
| People | 2 |
| Agreements | 2 |
| Transactions | 9 |
| Active transactions | 9 |
| Journal entries | 13 |
| Journal lines | 26 |
| Project settlements | 1 |
| Settlement allocations | 2 |
| Transactions without a journal entry | 0 |
| Unbalanced posted journal entries | 0 |
| Posted journal entries without lines | 0 |
| Accounts with non-zero opening balance | 0 |
| Profiles without matching Auth users | 0 |
| Unexpected legacy profile roles | 0 |

The existing Production profiles are one `owner` and one `operator`, each mapped to an existing Auth user. Their user IDs and names must be mapped to the new organization membership model during the controlled cutover; do not copy Development test identities or test organizations into Production.

These checks are an initial integrity snapshot, not a full account-by-account reconciliation. Before/after cutover checks must also compare posted journal totals and per-account balances, row counts for every financial table, and all legacy percentage values.

## Migration design implications

1. Build a **Production-specific forward-only migration set** from the live Production catalog. Do not replay the 119 Development migrations or the 63 Production migration records as if either history were a prefix of the other.
2. Obtain a verified, restorable Production backup and rehearse on an isolated restored clone before scheduling cutover.
3. Confirm the Production organization's legal name and display name. Create exactly one organization for the existing ledger; do not clone either of Development's two test organizations.
4. Map the existing Production `owner` to `organization_owner` and the existing `operator` to `operator`. Keep the legacy profile rows as a compatibility bridge until the app cutover is verified.
5. Add nullable `organization_id` columns to the 27 existing financial tables. Backfill the one confirmed Production organization ID across all historical rows, then assert zero nulls and zero cross-tenant references before enforcing NOT NULL and tenant-aware composite foreign keys.
6. Create the 18 new tenant-scoped tables only after their parent/control-plane dependencies exist. Create other new control-plane tables in dependency order.
7. Preserve all legacy financial IDs, timestamps, transaction statuses, journal rows, settlement snapshots, and amounts. Never copy Development financial data into Production.
8. Review each Production SECURITY DEFINER financial function and replace legacy role-only authorization with active-organization and role checks before exposing the commercial app. Fixed search_path and authenticated-only grants do not by themselves provide tenant isolation.
9. Keep the cutover fail-closed: no tenant data should become readable/writable until membership, subscription access, row backfill, RLS, and RPC guards are all valid.

## Known legacy field transformations

The Development branch renames:
- `agreements.baba_profit_cut_pct` to `developer_profit_share_pct`
- `settlement_agreement_snapshots.baba_profit_cut_pct` to `developer_profit_share_pct`
- `settlement_allocations.baba_profit_cut` to `developer_profit_share`
- `projects.baba_loss_share_pct` to `legacy_developer_loss_share_pct`

Treat these as data-preserving renames only after verifying the target definitions and dependent function/view bodies. Preserve every stored numeric value exactly. The historical `party_type='owner'` settlement allocation needs explicit compatibility handling; do not silently reinterpret it as an investor allocation.

## Go / no-go gates

**No-go until all are true:**
- [ ] Backup completed and restored successfully into a separate environment.
- [ ] Production organization legal/display names confirmed.
- [ ] All 27 existing tables and 18 new tenant-scoped tables mapped in a dependency graph.
- [ ] All tenant backfills complete with zero null organization IDs.
- [ ] All composite foreign keys validate with zero cross-tenant/orphaned references.
- [ ] All financial row counts, journal totals, and per-account balances match the pre-migration snapshot.
- [ ] Every callable financial SECURITY DEFINER function is reviewed for tenant and role authorization.
- [ ] RLS and subscription gates are tested for owner, operator, viewer, unauthenticated, and cross-tenant access.
- [ ] Rollback/restore procedure and maintenance window rehearsed.
- [ ] Explicit approval obtained before any Production migration, merge, or deployment.

## Actions performed in this assessment

Read-only catalog and data-integrity queries were run against Development and Production. The repository was inspected on `commercial-v2`.

**No DDL, DML, migration, branch merge, Production deployment, payment activation, or live financial-data modification was performed.**
