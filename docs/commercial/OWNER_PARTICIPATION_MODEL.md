# Owner participation in project profit and loss

Status: accounting rule captured; implementation and acceptance tests pending.
Environment: development branch `commercial-v2` only. Do not apply changes to Production.

## Required business rule

The owner's capital participation in a project must determine the owner's share of both project profit and project loss. The same participation percentage is used on both sides. It must not be configured as an unrelated loss-only percentage.

For a project where the owner contributes 1 of 24 equal-value participation units, the owner's project share is 1/24 (4.166666...%). The owner receives that percentage of project profit and bears that same percentage of project loss.

For a capital-return example, if the owner's contributed capital is EGP 2 and the project earns EGP 0.50 for every EGP 1 of capital, the owner's profit is EGP 1, in addition to return of the EGP 2 capital (subject to available cash and the project's approved settlement/closure rules).

## Keep separate from the existing family profit cut

The owner's capital participation is not the same thing as `baba_profit_cut_pct`. The latter remains a separately agreed percentage of an investor's personal profit after applicable prior-loss recovery, and it is not a percentage of total project profit or investor capital. It must not be repurposed to represent owner capital participation.

## Current implementation findings (Development read-only review, 2026-11-24)

- `projects.baba_loss_share_pct` stores a manually entered loss-only percentage.
- `projects.profit_distribution_method` and `projects.loss_distribution_method` can be selected independently.
- `agreements` stores investor capital and separate investor profit/loss allocation percentages.
- The current settlement routine `private.prepare_project_settlement_v2(uuid)` calculates investor profit allocation and investor loss allocation through separate paths.
- The owner allocation row currently receives the sum of investor `baba_profit_cut_pct` amounts as its profit base, while its current loss share is calculated from `projects.baba_loss_share_pct`. That combines two distinct concepts and does not represent an owner's capital participation.
- The current `projects` table has no owner-contributed-capital field or owner-capital contribution ledger. The current schema therefore cannot reliably derive an owner capital percentage or historical percentage changes.
- The Development financial tables currently contain no real project/agreement/settlement data to use for a historical balance migration or reconciliation.

## Implementation requirements

1. Model owner capital contributions as auditable project-level capital movements with effective dates and reversals; do not use a free-form percentage as the source of truth.
2. Derive the owner's participation percentage from owner capital and investor capital applicable to the settlement period. Preserve the historical percentage in settlement snapshots so later capital movements cannot rewrite approved settlements.
3. Use the derived owner percentage for both owner profit and owner loss.
4. Allocate the remaining project profit/loss to investors using the project's selected investor allocation method, normalized/scaled to the investor portion so owner plus investors reconcile to 100% of the project result.
5. Keep investor-specific `baba_profit_cut_pct` calculations separate and preserve the existing rule that the cut applies only to that investor's personal profit after prior-loss recovery.
6. Preserve loss carry-forward/recovery, approved-settlement immutability, journal balancing, tenant scoping, idempotency, and project-closure controls.
7. Do not silently reinterpret old `baba_loss_share_pct` values. Provide an explicit compatibility/migration plan and flag projects whose historical owner-capital basis is unknown.
8. Retire or make read-only the independent loss-only owner percentage control after the new capital model is fully implemented and tested.

## Required regression scenarios

- Owner capital 1 of total capital 24: owner receives and bears exactly 1/24 of project profit/loss.
- Owner capital EGP 2 at 50% project return: EGP 1 owner profit, with EGP 2 capital separately returned.
- A project loss uses the exact same owner percentage as profit.
- Investor profit and loss allocations plus owner allocation reconcile to 100% of the project result without over-allocation.
- Changing owner/investor capital after an approved settlement does not alter the old settlement snapshot.
- Owner capital additions, withdrawals, and reversals are effective-dated and cannot rewrite prior periods.
- Investor prior-loss recovery occurs before calculating the separate family profit cut.
- Family profit cut is never calculated on total project profit, owner capital, or project capital.
- Empty, zero-capital, over-100%, duplicate, cross-tenant, and overlapping-period cases fail safely.
- Journal entries remain balanced and repeated requests remain idempotent.

## Release gate

Do not ask the user to perform a real financial acceptance test until the schema, UI, settlement RPCs, snapshots, migration safety, and regression checks are implemented and verified on Development; then provide a controlled test script using a clearly labeled test project and test accounts. Production and `main` remain untouched until separately approved.
