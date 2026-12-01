# Mizan Doc — Edit, Cancel and Journal Reversal RPC Review (2026-12-01)

Status: Read-only Production/Development function comparison. No database writes performed.

The user reports that they personally tested organization isolation and that it passed. This review records that as a user-reported test result; it does not replace the separately required restored-clone evidence, concurrency tests, or full RPC negative-test matrix.

## Function paths
- Frontend-facing Development functions: public.edit_transaction SECURITY INVOKER -> private.edit_transaction SECURITY DEFINER; public.cancel_transaction SECURITY INVOKER -> private.cancel_transaction SECURITY DEFINER; public.record_and_post_transaction with request_id SECURITY INVOKER -> private 9-argument implementation.
- public.reverse_transaction_journal is SECURITY DEFINER and is not executable by authenticated directly.
- Production currently exposes edit_transaction and cancel_transaction as public SECURITY DEFINER functions, and reverse_transaction_journal is also public SECURITY DEFINER. Production bodies use legacy public.current_user_role() and do not verify organization ownership.

## Findings

### 1. Development edit_transaction
Positive:
- Checks organization ownership for original transaction, optional project/person, and both account IDs before processing.
- Requires active organization role owner/accountant.
- Requires request_id and a meaningful reason.
- Locks request_id and original transaction.
- Refuses to edit inactive/superseded transactions and payments belonging to settlement/closure workflows.
- Reverses the old journal, marks original transaction superseded, creates replacement through the idempotent transaction path, links replacement, and writes an audit record.
- Sequence is inside one database transaction; confirm atomic rollback with failure-injection tests.

Risks / verification:
- Idempotency lookup `SELECT id FROM public.transactions WHERE request_id = p_request_id` is global, not organization-scoped. Current global unique index makes collisions impossible but a request ID belonging to another organization can still change the response path (generic used-in-another-operation error). Prefer organization-scoped lookup and unique index `(organization_id, request_id)` after validating existing data and migration implications.
- Confirm organization identity on reversal journal header and journal lines is assigned by triggers and enforced by composite foreign keys.
- Confirm role vocabulary: function allows organization_owner and accountant. The Development private.current_user_role resolver maps organization_owner to owner, accountant to accountant, and operator to operator. The sampled Development organization_members aggregate showed two organization_owner rows and no accountant/operator rows; verify intended user-role assignments and least-privilege matrix before release.

### 2. Development cancel_transaction
Positive:
- Calls require_financial_record_org for transaction before selecting it.
- Restricts cancellation to owner role.
- Requires a meaningful reason.
- Locks transaction, requires active status, and blocks cancellation of settlement/closure payments from generic transaction screen.
- Calls journal reversal, marks transaction cancelled, and writes audit record.

Risks / verification:
- Role check uses public.current_user_role() = owner. I inspected the Development resolver: public.current_user_role() delegates to private.current_user_role(), which resolves the active organization from the validated x-organization-id header (or a single active membership) and maps organization_owner -> owner, accountant -> accountant, operator -> operator. So this is tenant-aware in Development, not the legacy global Production resolver. Still test owner/operator behavior with explicit organization switching.
- Calls public.reverse_transaction_journal. That routine itself checks transaction organization; it is SECURITY DEFINER and authenticated cannot execute it directly. Confirm journal header and lines inherit transaction organization and all account IDs belong to that organization.
- Test exactly-once behavior under two concurrent cancel requests; row lock and reversal pointer should prevent a second reversal.

### 3. Development reverse_transaction_journal
Positive:
- Explicitly verifies transaction belongs to current organization.
- Locks transaction and original posted journal entry.
- Requires exactly one original journal header and verifies non-empty, balanced journal lines.
- Creates reversal entry by swapping debit and credit, posts it, and links reversal ID to transaction.
- Authenticated direct execution is false in current privilege check.

Required proof:
- Reversal journal header is inserted with transaction_id = NULL; therefore organization_id must be populated by an active-organization trigger, not inferred from transaction FK. Verify trigger and prove it cannot attach reversal to a different tenant.
- Verify every copied journal line account_id belongs to same organization as original transaction.
- Test failed reversal insertion leaves no orphan header or lines.

### 4. Production gaps
Production edit_transaction, cancel_transaction and reverse_transaction_journal are public SECURITY DEFINER functions, use global current_user_role(), select transaction and journal rows by UUID without tenant checks, and call one another in a privileged execution path. Port them as a coordinated set, not independently wrapped.

## Restored-clone acceptance tests
- Owner and operator/accountant permissions match approved role matrix.
- Cross-organization transaction UUID rejected for edit, cancel, and reverse.
- Cross-organization project/person/account IDs rejected for edit replacement.
- Settlement and project-closure payments remain protected from generic edit/cancel.
- Edit creates one reversal and one replacement, linked to original.
- Replaying same edit request returns same replacement without duplicate reversal/audit rows.
- Same request UUID in another organization cannot reveal or affect first organization's transaction.
- Two simultaneous edit requests create only one replacement and one reversal.
- Two simultaneous cancel requests create only one reversal.
- Reversal journal header and every line have same organization_id as original transaction and account.
- All posted original and reversal entries remain balanced.
- Audit log contains correct actor, reason, old state, and new state.
- Direct authenticated invocation of private reverse implementation remains denied.

## Release disposition
Do not run Production DDL/DML for these functions yet. Port three Production functions together, reconcile role mapping, fix organization-scoped idempotency, and prove reversal-header tenant assignment on a restored Production clone first.