# Owner participation in project profit and loss

Status: accounting rule captured; implementation and acceptance tests pending.
Environment: development branch `commercial-v2` only. Do not apply changes to Production.

## Required business rule

The owner's capital participation in a project must determine the owner's share of both project profit and project loss. The same participation percentage is used on both sides. It must not be configured as an unrelated loss-only percentage.

For a project where the owner contributes 1 of 24 equal-value participation units, the owner's project share is 1/24 (4.166666...%). The owner receives that percentage of project profit and bears that same percentage of project loss.

For a capital-return example, if the owner's contributed capital is EGP 2 and the project earns EGP 0.50 for every EGP 1 of capital, the owner's profit is EGP 1, in addition to return of the EGP 2 capital (subject to available cash and the project's approved settlement/closure rules).

## Keep separate from the existing developer profit share

The owner's capital participation is not the same thing as `developer_profit_share_pct`. The latter remains a separately agreed percentage of an investor's personal profit after applicable prior-loss recovery, and it is not a percentage of total project profit or investor capital. It must not be repurposed to represent owner capital participation.

## Current implementation findings (Development read-only review, 2026-11-24)

- `projects.legacy_developer_loss_share_pct` stores a manually entered loss-only percentage.
- `projects.profit_distribution_method` and `projects.loss_distribution_method` can be selected independently.
- `agreements` stores investor capital and separate investor profit/loss allocation percentages.
- The current settlement routine `private.prepare_project_settlement_v2(uuid)` calculates investor profit allocation and investor loss allocation through separate paths.
- The owner allocation row currently receives the sum of investor `developer_profit_share_pct` amounts as its profit base, while its current loss share is calculated from `projects.legacy_developer_loss_share_pct`. That combines two distinct concepts and does not represent an owner's capital participation.
- The current `projects` table has no owner-contributed-capital field or owner-capital contribution ledger. The current schema therefore cannot reliably derive an owner capital percentage or historical percentage changes.
- The Development financial tables currently contain no real project/agreement/settlement data to use for a historical balance migration or reconciliation.

## Implementation requirements

1. Model owner capital contributions as auditable project-level capital movements with effective dates and reversals; do not use a free-form percentage as the source of truth.
2. Derive the owner's participation percentage from owner capital and investor capital applicable to the settlement period. Preserve the historical percentage in settlement snapshots so later capital movements cannot rewrite approved settlements.
3. Use the derived owner percentage for both owner profit and owner loss.
4. Allocate the remaining project profit/loss to investors using the project's selected investor allocation method, normalized/scaled to the investor portion so owner plus investors reconcile to 100% of the project result.
5. Keep investor-specific `developer_profit_share_pct` calculations separate and preserve the existing rule that the cut applies only to that investor's personal profit after prior-loss recovery.
6. Preserve loss carry-forward/recovery, approved-settlement immutability, journal balancing, tenant scoping, idempotency, and project-closure controls.
7. Do not silently reinterpret old `legacy_developer_loss_share_pct` values. Provide an explicit compatibility/migration plan and flag projects whose historical owner-capital basis is unknown.
8. Retire or make read-only the independent loss-only owner percentage control after the new capital model is fully implemented and tested.

## Required regression scenarios

- Owner capital 1 of total capital 24: owner receives and bears exactly 1/24 of project profit/loss.
- Owner capital EGP 2 at 50% project return: EGP 1 owner profit, with EGP 2 capital separately returned.
- A project loss uses the exact same owner percentage as profit.
- Investor profit and loss allocations plus owner allocation reconcile to 100% of the project result without over-allocation.
- Changing owner/investor capital after an approved settlement does not alter the old settlement snapshot.
- Owner capital additions, withdrawals, and reversals are effective-dated and cannot rewrite prior periods.
- Investor prior-loss recovery occurs before calculating the separate developer profit share.
- Developer profit share is never calculated on total project profit, owner capital, or project capital.
- Empty, zero-capital, over-100%, duplicate, cross-tenant, and overlapping-period cases fail safely.
- Journal entries remain balanced and repeated requests remain idempotent.

## Release gate

Do not ask the user to perform a real financial acceptance test until the schema, UI, settlement RPCs, snapshots, migration safety, and regression checks are implemented and verified on Development; then provide a controlled test script using a clearly labeled test project and test accounts. Production and `main` remain untouched until separately approved.


## Detailed calculation contract (implementation target)

### Capital basis at a settlement cutoff

- Treat each owner's capital contribution as a signed, auditable movement with an effective date, posting timestamp, status, and reversal link. A reversal is a new compensating movement; posted history is never edited or deleted.
- Calculate owner capital and each investor's capital as the net posted capital movements effective on the settlement cutoff. Exclude draft, rejected, and reversed source movements; include posted reversals as compensating movements.
- Let `C_owner` be the owner's net contributed capital and `C_investors` be the sum of active investors' net contributed capital for the same cutoff. Require both to be non-negative and `C_owner + C_investors > 0`.
- The owner's capital participation is `C_owner / (C_owner + C_investors)`. The investor pool is the exact remainder, `1 - owner_participation`. Do not round percentages before calculating money; round currency allocations only at the final currency precision and assign any rounding remainder deterministically so allocations reconcile exactly.

### Project result allocation

- Allocate the project's positive or negative net result using the same capital participation weights. Owner gross profit is `max(net_result, 0) * owner_participation`; owner current loss is `max(-net_result, 0) * owner_participation`.
- The investors collectively receive/bear the remaining project result. Within that investor pool, retain the project's selected investor allocation method (capital or agreement percentages), normalize investor weights to 100% of the investor pool, and reject zero or invalid denominators. Investor weights must not cause owner plus investor allocations to exceed the project's result.
- Example: if owner capital is EGP 2, investor capital is EGP 2, and project net profit is EGP 2, owner gross profit is EGP 1 and the investor pool receives EGP 1 before investor-specific recoveries and developer profit shares. If the net result is a loss of EGP 2, owner current loss is EGP 1 and investors collectively bear EGP 1.
- The owner's capital return is a separate principal/liability reconciliation at withdrawal or project closure; it is not profit and must never be included in `net_profit_entitlement`.
- The developer profit share remains calculated investor-by-investor only after that investor's prior-loss recovery. It is not part of the owner's capital participation and does not increase or reduce the owner's capital percentage.

### Historical snapshots and safe rollout

- Every prepared settlement must snapshot the cutoff date, owner capital, total investor capital, owner participation percentage, and the resulting per-party allocation percentages. Approval freezes these values.
- A later owner contribution, investor contribution, withdrawal, or reversal affects only settlements whose cutoff includes its effective date. It cannot rewrite an already approved settlement.
- Existing `legacy_developer_loss_share_pct` values are legacy data, not evidence of owner capital. Keep them read-only during transition, mark existing projects as requiring owner-capital opening-balance confirmation, and block new settlement preparation for a project until its owner-capital basis is explicitly established. Never silently convert the legacy percentage into a capital amount.
- Roll out in stages: schema + RLS/tenant constraints; audited movement RPCs; settlement snapshots and allocation RPC; UI; regression suite; then controlled acceptance testing. Each stage must be deployed and verified on Development before the next stage.


## Development implementation status (2026-11-24)

### Completed database foundation

- Applied Development migration `20261124144209_create_project_owner_capital_ledger`.
- Applied Development migration `20261124144317_harden_project_owner_capital_idempotency`.
- Added `project_owner_capital_movements` as an immutable, tenant-scoped, effective-dated ledger.
- Contributions, withdrawals, and reversals create balanced posted journal entries against the project's funds account and a dedicated owner-capital equity account.
- Reversal rows compensate for source movements; posted rows cannot be edited or deleted.
- Requests are idempotent and reject reuse of a request key with a different payload.
- Projects require an explicit owner-capital opening-basis confirmation, including an explicit zero balance. Positive opening balances are posted through the same double-entry ledger.
- Direct table writes are revoked; authenticated users have tenant-scoped read access and use guarded RPCs for writes.

### Verification completed

- Development-only rollback test exercised zero opening confirmation, contribution, withdrawal, reversal, full reversal, insufficient-capital rejection, idempotent retry, mismatched idempotency payload rejection, tenant read access, immutable direct-write restriction, and balanced journal entries.
- Test fixtures were rolled back; no test financial records remain.
- Development Health Advisor: zero findings.
- Development Security Advisor still reports the pre-existing leaked-password-protection warning. No new finding was reported in the Health Advisor.

### Still pending before owner participation is active in settlements

- Integrate the owner's capital percentage into `prepare_project_settlement_v2`, using the same owner percentage for profit and loss and scaling the investor pool to the remainder.
- Keep investor-specific `developer_profit_share_pct` separate and payable only through the post-closure developer entitlement workflow.
- Add immutable owner-capital settlement snapshots and owner-capital loss carry-forward/recovery.
- Update project closure reconciliation so the owner's capital principal, owner's capital profit, and the separate developer profit share are not conflated.
- Add the project UI for opening-balance confirmation, owner-capital movements, current balance, and calculated participation percentage.
- Run the complete settlement regression suite, frontend build, migration-safety checks, and browser/API acceptance tests.

Do not use the owner-capital ledger as a settlement allocation source until the pending settlement integration and closure reconciliation are complete. Production and `main` remain untouched.


### Settlement and closeout integration (Development, 2026-11-24)

- `prepare_project_settlement_v2` now requires an explicitly confirmed owner-capital basis and calculates the owner percentage from net posted owner capital at the settlement cutoff divided by owner capital plus investors' net posted contributions (investment transactions less withdrawals) at the same cutoff. Investors with positive contributed capital must have an agreement covering the settlement period; otherwise preparation is rejected.
- The same owner percentage is applied to project profit and project loss. The remaining percentage is the investor pool.
- Investor profit and loss distribution methods remain separately configurable; each method's investor weights are normalized to the investor pool. The capital method uses each investor's actual net contribution; the agreement method normalizes the agreed weights across investors with positive actual capital. The contractual agreement amount is retained separately from `actual_capital_amount` in each agreement snapshot.
- Rounding occurs at the amount allocation step, with the final investor receiving the deterministic remainder so the allocated pools reconcile exactly.
- Owner capital profit and loss are stored as `party_type='owner_capital'`; owner capital losses have their own carry-forward and recovery path.
- New settlements store the separate developer profit entitlement under `party_type='developer'`. Historical approved rows stored as `party_type='owner'` remain readable and payable for compatibility. The developer entitlement is calculated from each investor's profit only after that investor's prior losses are recovered, and it receives no project-loss allocation.
- `settlement_owner_capital_snapshots` records the owner and investor actual capital bases, cutoff date, participation percentage, investor-pool percentage, and both investor distribution methods. `settlement_agreement_snapshots.actual_capital_amount` preserves each investor's net posted contribution separately from the contractual amount. Approved snapshots are immutable.
- Project closure now requires the owner's capital principal to have been returned, reconciles cash against the separate developer entitlement plus owner-capital profit entitlement, and accrues the two liabilities to separate accounts.
- Developer/developer closeout payments continue through the existing developer entitlement workflow. Owner-capital profit payments use the separate `project_owner_capital_closure_payments` ledger and can be reversed with an auditable journal reversal.

### Settlement/closure regression verification

- Verified a 1 EGP owner contribution against 23 EGP investor capital: owner participation is 1/24 (approximately 4.1667%).
- On 24 EGP profit, owner capital profit is 1 EGP; investor pool is 23 EGP; a 10% developer share on the investor's post-loss-recovery profit is 2.30 EGP.
- On 24 EGP loss, owner capital loss is 1 EGP and investor loss is 23 EGP. The developer entitlement receives no loss allocation.
- After approving the loss period, the next 24 EGP profit period first recovers the owner's 1 EGP loss and the investor's 23 EGP loss; no developer share is accrued until the investor's loss is recovered.
- Verified closeout with 20.70 EGP investor profit paid, 1 EGP owner principal returned, 2.30 EGP developer entitlement and 1 EGP owner-capital profit accrued separately, both payouts posted, owner-capital payout reversed and re-paid, and cash reconciled to zero.
- All QA fixtures were executed inside rollback transactions. No test financial records remain in Development.

### Remaining release gates

- Complete live browser/API acceptance testing of the project owner-capital panel, settlement preparation/approval, closure, and both payout workflows.
- Verify deployed Cloudflare Pages build and preview behavior after the current branch changes.
- Review the new migrations and manual SQL tests as a single release candidate; Production and `main` remain untouched.
- Do not invite real users or treat the product as ready for real financial operations until these gates pass.


- The project workspace now exposes owner-capital opening-balance confirmation, contribution/withdrawal entries, movement history, reversals, and a current participation preview. The preview is informational; settlement calculations use the capital balance at each settlement cutoff.
- Direct client inserts/updates cannot set or alter the owner-capital basis fields. Those fields can only be established through the guarded confirmation RPC.
- Direct writes to movement, snapshot, and owner-capital closeout-payment ledgers are revoked; changes flow through tenant-scoped, role-checked RPCs.
- Development Health Advisor remains at zero findings; Performance Advisor reports zero unindexed foreign keys. The only Security Advisor finding remains the pre-existing disabled leaked-password protection setting.


- A fully owner-funded project is valid: when owner capital is positive and investor capital is zero, the owner receives 100% of project profit/loss. A project with neither owner nor investor actual capital is rejected.
- Any negative investor capital balance blocks settlement preparation. Positive investor capital without an agreement covering the settlement period also blocks preparation, rather than silently excluding that capital.


- The manual validation suite also verifies that settlement preparation rejects both positive investor capital without a covering active agreement and any negative investor capital balance. These fixtures are rollback-only.


## Terminology update — 2026-11-24

The separate profit entitlement is named the **developer profit share** throughout the product. Its calculation and closeout timing are unchanged: it is agreed per investor, applies only to that investor's profit after prior-loss recovery, is not calculated on project-wide profit or capital, and remains accrued until project closeout. The developer share is separate from the project owner's actual capital participation and profit/loss allocation.
