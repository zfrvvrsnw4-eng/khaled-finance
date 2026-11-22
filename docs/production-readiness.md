# Production readiness — Khaled Finance

Last reviewed: 2026-11-23

## Verified in the current Supabase project

- The database migrations recorded by Supabase are mirrored in `supabase/migrations` in GitHub.
- GitHub Actions runs `tsc -b && vite build`; the latest completed run should be checked before release.
- Journal integrity query: no active transactions without a posted entry, no posted entries without lines, and no unbalanced posted entries.
- Investor settlement accrual, partial payout, retry, overpayment rejection, owner-allocation rejection, test-account rejection, and reversal were exercised in a rollback-only transaction. The payable liability and cash were checked after payout and after reversal; all test rows were rolled back.
- A complete rollback-only lifecycle was tested: approve a mixed investor/owner settlement, accrue the investor liability, pay the investor, close the project, accrue the owner's deferred liability, pay the owner after closure, and reverse that owner payment. Both liabilities and cash balances matched at every stage; the project ended as completed inside the test transaction, then the entire test was rolled back.
- Owner closure accrual, payout, and reversal were exercised in a rollback transaction: the payable liability was accrued at closure, payment was capped by the saved due and available liability/cash, the journal posted, duplicate request returned the original payment, and reversal restored both liability and cash balances. Shared cash, test-named cash, overpayment, and Operator payout were rejected; closure also rejects test-named project cash.
- Negative-path checks were exercised in rollback transactions: overpayment rejected, owner allocation rejected from periodic investor payout, insufficient cash rejected, investor-specific over-withdrawal rejected even when the project-wide fund account had enough, valid withdrawal accepted, and editing an existing withdrawal did not double-count the old transaction.
- Expense overdraft and direct transfer between two different project-scoped cash accounts were rejected in rollback tests.
- Transfer from a project-funds account to its project-scoped cash account was tested: both balances updated correctly; cross-project and cross-currency transfers were rejected.
- Direct authenticated INSERT/UPDATE on `settlement_payments` and `project_closure_payments` is disabled; payout/reversal goes through owner-checked RPC functions.
- Payout RPCs and the interface reject accounts whose names contain `test`, so the remaining test cash/bank accounts cannot be used for investor or owner payouts.
- The internal journal reversal helper is not executable directly by authenticated or anonymous API roles.
- Supabase health advisor returned no lints. The performance advisor no longer reports unindexed foreign keys.

## Not yet proven / release blockers

- No end-to-end browser session was run as both Owner and Operator. A successful TypeScript/Vite build is not an end-to-end test.
- Cloudflare Pages deployment was not verified from this repository's GitHub Actions workflow.
- Supabase Auth leaked-password protection is disabled and must be enabled in Authentication settings.
- The current database still contains test projects, test accounts, and test transactions. The test bank account has a negative balance. The dashboard displays a warning; new transaction, agreement, settlement, and closure forms hide test projects/accounts, and payout RPCs reject test-named accounts. Do not use dashboard totals as real financial figures until test records are reviewed and isolated.
- One intentionally unbalanced journal entry remains in `draft` status for testing; it is not included in posted balances and was not deleted.
- There is currently only one non-test account, a shared cash account with a zero balance; there are no real project-scoped cash/bank accounts yet.
- Investor profit entitlements are accrued as a separate project liability when a settlement is approved. Investor payout debits that liability and credits the selected EGP cash/bank account; the RPC checks the remaining allocation, accrued liability balance, cash balance, non-test account, and request idempotency. Reversal restores both liability and cash.
- Owner-only project closure is implemented with a final approved settlement and checks for fully returned investor capital, fully paid investor profits, cleared party losses, closed investor agreements, no post-close transactions, reconciled project cash, and no unsettled income/expense periods. At closure, the owner's accumulated entitlement is posted as a debit to the owner profit distribution equity account and a credit to a dedicated owner payable liability account; it is not paid during periodic settlement.
- Owner accumulated-profit payout after closure is implemented through a separate owner-only payment ledger. Payment debits the accrued owner payable liability and credits a project-scoped cash/bank account; it includes idempotent request IDs, active/non-test account checks, available-cash and accrued-liability balance validation, and a reversal that restores both cash and the liability. Shared cash is intentionally rejected for project closure payout. The periodic settlement flow still cannot pay the owner's share.
- Investor capital return continues to use the existing project withdrawal transaction, and reinvestment into a new project uses the investor investment transaction. The exact shared-cash versus project-funds accounting flow still needs final accounting sign-off before live use; see the capital movement note below.
- The capital movement model still needs final accounting sign-off before live use. The current design records an investor contribution as an `investment` transaction (debit project-funds asset, credit that investor's capital account); moving the contribution into the project's actual cash/bank is a separate validated transfer from project-funds to cash/bank. Project-funds ↔ cash/bank and shared-treasury ↔ project-cash transfers are supported with project-scope, currency, and available-balance validation. Confirm this two-step representation matches the real cash-handling process before entering live capital. Before closure, project-specific cash/bank accounts must hold exactly the accrued owner amount while project-funds accounts are zero. Reconcile the exact investor-treasury → project-funds → expense/return flow with the agreed separation of investor, project, and personal funds before recording real capital.
- The investor payable-accrual/payout/reversal and owner closure accrual/payout/reversal flows passed rollback-only database tests. The tests covered partial payments, idempotent retries, overpayment rejection, test/shared account rejection, Operator denial, balanced journals, and reversal restoring liabilities/cash. All test transactions were rolled back; no live settlement approval, project closure, or payment rows were created.
- Overlapping draft/approved settlement periods are rejected by a transaction-safe database trigger and checked again during settlement preparation and final project closure.
- Project closure rejects project funds/cash/bank accounts in currencies other than EGP; this rejection was verified in a rollback-only database test.
- Database migration versions and repository migration files are synchronized.
- The repository contains additive migrations for the existing database, not a complete schema baseline for provisioning a brand-new Supabase project.

## Safe operating rules

- Never delete the remaining draft test entry or test data automatically.
- Do not pay the owner from a periodic settlement.
- Do not insert into `settlement_payments` directly.
- Use project-scoped cash/bank accounts for project cash and mandatory project closure payouts. Shared cash/bank accounts remain available for ordinary investor payouts only.
- Back up the database before any production data cleanup or migration rollback.
