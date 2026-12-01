# Khaled Finance — Commercial Acceptance Test Plan

Status: **Not yet production-approved**  
Target branch: `commercial-v2`  
Execution environment: isolated Development tenant or a restored Production clone only. Never run destructive or financial test cases against live Production.

## Test rules

1. Use a dedicated test organization, test users, and clearly labelled test accounts/projects.
2. Record the starting account balances and posted journal totals before each scenario.
3. Use unique request UUIDs for first attempts; reuse the same UUID only when testing retry/idempotency.
4. After every financial action, verify the transaction, posted journal entry, journal lines, and any domain payment/movement record. A success toast alone is not evidence.
5. For expected failures, verify that no transaction, journal, payment, balance change, or partial side effect remains.
6. Capture screenshots and SQL evidence with IDs redacted before marking a test passed.
7. A test passes only when both the UI result and the database ledger assertions agree.

## A. Authentication, organization isolation, and roles

| ID | Scenario | Expected result |
|---|---|---|
| AUTH-01 | Sign in with valid owner credentials | User reaches only their active organization and permitted screens. |
| AUTH-02 | Sign in with invalid password | Generic failure; no session or protected data. |
| AUTH-03 | Refresh browser with active session | Session is restored without duplicate profile or organization records. |
| AUTH-04 | Sign out, then use browser Back | Protected screens/data are not accessible. |
| TEN-01 | Owner switches between organizations they belong to | Every query and mutation remains scoped to the selected organization. |
| TEN-02 | User from organization A attempts to read organization B IDs | No rows or mutation access; server-side RLS/RPC denies access. |
| TEN-03 | Remove or invalidate active organization membership | App fails closed; it must not fall back to unscoped data. |
| ROLE-01 | Owner creates/updates permitted records | Allowed and audited. |
| ROLE-02 | Operator attempts owner-only settings, user management, or destructive actions | Denied by the database, not merely hidden in the UI. |
| ROLE-03 | Accountant records permitted transactions but attempts owner-only closure/configuration | Financial entry allowed where intended; owner-only action denied. |
| ROLE-04 | Viewer attempts any write through UI and direct RPC | Denied by database privileges/RLS/RPC authorization. |

## B. Chart of accounts and ledger integrity

| ID | Scenario | Expected result |
|---|---|---|
| LED-01 | Create an active EGP cash/bank account with opening balance | Opening journal is balanced and posted exactly once. |
| LED-02 | Attempt duplicate account or invalid normal balance | Validation blocks it; no partial account/journal. |
| LED-03 | View account balance | Balance is calculated from posted journal lines only. |
| LED-04 | Create a transaction with amount zero/negative | Rejected; no financial records created. |
| LED-05 | Attempt transaction with inactive or wrong-currency account | Rejected; no side effects. |
| LED-06 | Inspect every posted journal | Total debits equal total credits within EGP 0.01. |
| LED-07 | Retry the same request UUID | Same result is returned or safely recognized; no duplicate transaction/journal. |

## C. Receipts, payments, transfers, and reversals

| ID | Scenario | Expected result |
|---|---|---|
| CASH-01 | Record a receipt into an eligible account | One active transaction and one balanced posted journal. |
| CASH-02 | Record a payment within available balance | One active transaction and balanced journal; balance decreases correctly. |
| CASH-03 | Attempt payment above available balance | Rejected with available/required amount; no records or balance changes. |
| TRF-01 | Transfer a partial amount between two eligible accounts in the same scope | Only the entered amount moves; source retains its remainder; destination increases by the same amount. |
| TRF-02 | Attempt transfer between different project scopes | Rejected; no transaction/journal. |
| TRF-03 | Attempt transfer to/from an unsupported account type | Rejected. |
| TRF-04 | Retry the same transfer request UUID | No duplicate transfer. |
| REV-01 | Reverse an eligible posted transaction | Original remains in history; reversal is separately recorded and balanced. |
| REV-02 | Attempt to reverse the same transaction twice | Second reversal is rejected/idempotently recognized; no double reversal. |
| REV-03 | Inspect reports after reversal | Reversed movement is excluded from active totals while audit history remains visible. |

## D. Projects, agreements, investor capital, and settlements

| ID | Scenario | Expected result |
|---|---|---|
| PROJ-01 | Create a project and assign accounts | Account/project scope is consistent; unrelated projects cannot be selected. |
| AGR-01 | Create an investor agreement without an automatic expiry | Agreement remains active until explicitly changed/ended. |
| AGR-02 | Change an agreement after a settlement snapshot exists | Historical approved snapshot remains unchanged. |
| CAP-01 | Confirm owner capital basis | Confirmation is explicit, audited, and cannot be silently rewritten later. |
| CAP-02 | Record owner contribution/withdrawal | Project funds and owner capital movement reconcile; withdrawal cannot exceed available amount. |
| CAP-03 | Retry a capital movement with the same request UUID | No duplicate movement or journal. |
| SET-01 | Prepare a settlement | Preview totals reconcile to source transactions and approved agreement snapshots. |
| SET-02 | Approve settlement | Approval freezes the settlement figures but does not itself create a cash payout. |
| SET-03 | Calculate developer share | It is based only on each investor's personal realized profit after applicable prior-loss recovery, not total project profit or investor capital. |
| SET-04 | Review owner capital profit and developer share | Owner-capital profit is displayed separately from the developer's additional share. |
| SET-05 | Pay an investor in two partial payments | Paid, partially paid, and remaining amounts are correct; total paid never exceeds obligation. |
| SET-06 | Reverse a settlement payment | Reversal remains auditable and is removed from valid paid totals. |
| SET-07 | Re-run an already approved settlement | Existing snapshot and payments are not duplicated or mutated. |

## E. Project closure and automatic payouts — critical gate

Run only in a disposable test project with a fully documented opening balance.

| ID | Scenario | Expected result |
|---|---|---|
| CLOSE-01 | Configure a default project closure cash/bank account | Only an active, same-project, EGP cash/bank account with debit normal balance is accepted. |
| CLOSE-02 | Attempt closure with insufficient cash | Entire operation fails atomically; no party is paid and project remains active. |
| CLOSE-03 | Attempt closure with unapproved or mismatched final settlement date | Rejected; no payout or closure records. |
| CLOSE-04 | Execute a valid final closure | Every obligation is created and settled exactly once: investor capital, investor profit, owner capital, owner-capital profit, and developer share. |
| CLOSE-05 | Inject a failure during one payout step | Full database transaction rolls back; no partial payout, journal, payment, or completed project remains. |
| CLOSE-06 | Retry the same closure request UUID | No duplicate payouts or closure. |
| CLOSE-07 | Verify each recipient's payout | Each payment has matching transaction, posted balanced journal, payment record, account, amount, and recipient. |
| CLOSE-08 | Verify developer share timing | It is not paid during interim project settlements; it is payable only at final project close after funds are collected. |
| CLOSE-09 | Review close confirmation UX | Owner sees the complete payout result and remaining balance before the explicit final close confirmation. If the RPC closes the project in the same step as payout, the UI must clearly disclose that the confirmation authorizes both atomic payout and closure. |
| CLOSE-10 | Confirm project close | Project enters completed/archive only after the owner confirms; archive view shows final reconciliation and payout evidence. |
| CLOSE-11 | Close a project whose investor/owner principal is held in the selected cash/bank account while project_funds is zero or partially funded | The closure RPC transfers only the shortfall from the selected cash/bank account into project_funds, then performs validated principal returns. The full operation is atomic, project_funds ends at zero, and cash remaining equals owner/developer profit obligations. |
| CLOSE-12 | Review the new closure preview, then change a ledger balance before confirmation | Preview shows each party and amount; a stale preview cannot bypass database validation. The closure RPC either recomputes safely under locks or rejects and rolls back with no partial records. |
| CLOSE-13 | Compare developer share preview per investor with `settlement_allocations.developer_profit_share` and the aggregate `party_type IN (owner, developer)` allocation | Each investor has a separate developer-share line; the sum must match the aggregate developer liability within EGP 0.01. Any mismatch blocks confirmation. |

**Preview implementation added on commercial-v2:** the closure form now loads a read-only per-person preview for investor principal/profit, owner principal, developer share, owner-capital profit, selected cash source, project-funds balance, funding shortfall, and expected total outflow. It blocks the confirm action when the visible balance checks or known settlement/date preconditions fail, and the confirmation includes the calculated amounts. The preview is client-side and informational; the database RPC remains authoritative and revalidates under locks. Acceptance still requires exercising this flow with controlled test data, proving the figures match the database, testing stale-data changes between preview and confirm, and verifying the atomic rollback path. Do not split payouts and closure into separate commits.

The per-investor developer-share detail is read from each investor allocation’s `developer_profit_share`; the aggregate developer obligation is read from the separate developer allocation and must reconcile within EGP 0.01. A mismatch disables confirmation. The pre-confirmation preview must also surface the same blockers enforced by the finalization RPC: future active transactions, draft/future/overlapping settlements, missing owner-capital snapshot, unrecovered party losses, available/reserved units, unpaid active unit sales, active agreements beyond the closing date, and income/expense transactions outside approved settlement periods. Each blocker must disable confirmation and show a clear Arabic explanation.

## F. Financial reports and data exports

- Trial balance debits and credits match.
- General ledger agrees with account balances.
- Project statement agrees with project transactions and journal lines.
- Investor statement agrees with agreement snapshot, capital movements, profit allocation, payments, and reversals.
- Cash/bank report agrees with posted journal lines.
- Date filters use the intended local timezone and inclusive/exclusive boundaries consistently.
- CSV/print/export totals match the on-screen report; no hidden rows are omitted.
- Reversed and voided records are clearly distinguished from active posted amounts.

## G. Usability, responsive layout, and operational reliability

- Arabic RTL and English LTR both render correctly.
- Compact mode remains readable at 320px mobile width and on desktop; no amount, action, or validation text is clipped.
- Wide financial tables scroll horizontally without losing columns or row identity.
- Forms preserve input on validation errors and prevent accidental double submission.
- Loading, empty, permission-denied, and network-error states are understandable.
- Browser refresh during a pending request does not duplicate financial actions.
- Session expiry during a form submission fails safely and does not create partial ledger entries.
- Verify supported iOS Safari and desktop Chrome/Edge versions selected for launch.
- Verify backup restore and a documented rollback rehearsal before go-live.

## Release sign-off criteria

Production release remains blocked until all are true:

- [ ] Production backup restored successfully into a separate test environment.
- [ ] Production-specific forward-only migration set reviewed and rehearsed on that clone.
- [ ] Before/after row counts, legacy percentages, posted balances, and journal integrity match expected invariants.
- [ ] Organization mapping and owner/operator identities explicitly approved.
- [ ] Tenant isolation and role matrix pass, including direct RPC tests.
- [ ] All critical financial and closure tests pass with database evidence.
- [ ] Security advisor findings reviewed and accepted or remediated.
- [ ] Auth compromised-password protection enabled before public onboarding.
- [ ] Owner/operator acceptance sign-off recorded.
- [ ] Maintenance window, backup point, rollback steps, and post-deploy verification owner documented.
- [ ] Explicit authorization received before any Production migration, merge, or Production deployment.

**Important:** Passing this plan in Development is not proof that Production is ready. Production must be tested against its own restored data and schema.
