# Owner Capital Acceptance Checklist

Status: implementation and Development SQL regressions are complete; live browser/API acceptance remains pending.

## Preconditions

- Use the Development workspace only.
- Create a new test project with EGP accounts.
- Confirm the owner's opening capital through the owner-capital panel.
- Create an investor agreement and record the investor's actual contribution through a posted investment transaction.
- Keep the agreement's contractual amount distinct from the actual contribution.
- Never use Production data for this checklist.

## Functional scenarios

### 1. Actual capital determines participation

- Owner opening capital: EGP 1.
- Investor contractual agreement capital: EGP 230.
- Investor posted contribution: EGP 23.
- Expected settlement snapshot:
  - Owner capital: EGP 1.
  - Actual investor capital: EGP 23.
  - Owner participation: 1/24 = 4.1667%.
  - Investor pool: 95.8333%.
  - Agreement snapshot preserves contractual capital EGP 230 and actual capital EGP 23 separately.

### 2. Same owner percentage for profit and loss

- With EGP 24 net profit, owner-capital profit base must be EGP 1 and investor pool EGP 23.
- With EGP 24 net loss, owner-capital loss share must be EGP 1 and investor loss pool EGP 23.
- The owner percentage must not be configured independently for loss.

### 3. Loss recovery and developer entitlement

- Carry forward owner-capital and investor losses separately.
- On the next profitable settlement, recover each party's own prior loss before creating net payable profit.
- The developer cut is calculated only from the investor's profit remaining after investor loss recovery.
- The developer entitlement must not receive a project-loss allocation and must not be paid during periodic settlement.

### 4. Owner-only project

- Owner actual capital is positive; investor actual capital is zero.
- Expected owner participation is 100%.
- The owner receives all project profit/loss.
- No empty investor allocation is created.

### 5. Invalid investor capital

- Positive investor capital without an agreement covering the settlement period must block preparation.
- A negative investor capital balance must block preparation.
- A zero actual investor contribution must not be treated as invested capital solely because the agreement contains a contractual amount.

### 6. Project closure and separate entitlements

- Return investor principal and owner principal before closing.
- Reconcile project-funds cash to the sum of the developer entitlement and owner-capital profit entitlement.
- Record the two liabilities separately.
- Pay each entitlement through its own closeout workflow.
- Reverse an owner-capital payout with a reason and verify the journal reversal.
- Retry the same request ID/payload and verify idempotency; reuse the same request ID with a different payload must fail.

## Security and accounting checks

- Organization owner can view the owner's capital ledger and closeout history.
- Non-owner roles cannot record or reverse owner-capital movements or owner-capital closeout payments.
- Cross-organization records are inaccessible.
- Direct client inserts/updates/deletes against owner-capital movements, settlement snapshots, and closeout payment history are denied.
- Direct client writes to project owner-capital basis fields are denied.
- Approved settlement snapshots cannot be changed.
- Every posted financial journal entry is balanced.
- Cash, project-funds, investor-capital, owner-capital, and payable balances reconcile to the expected values.

## Release evidence required

- Latest Cloudflare Pages deployment is confirmed for the PR head.
- Browser/API end-to-end run covers the project panel, investment/withdrawal entry, settlement preparation/approval, closeout, separate payouts, and reversal.
- Screenshots or test logs record the expected values above.
- No Production schema or data changes are involved.


## Terminology update — 2026-11-24

The former parent/family profit entitlement is now named the **developer profit share** throughout the product. Its calculation and closeout timing are unchanged: it is agreed per investor, applies only to that investor's profit after prior-loss recovery, is not calculated on project-wide profit or capital, and remains accrued until project closeout. The developer share is separate from the project owner's actual capital participation and profit/loss allocation.
