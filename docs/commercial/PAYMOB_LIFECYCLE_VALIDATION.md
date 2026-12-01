# Paymob payment lifecycle validation — Development

Date: 2026-12-01  
Branch: `commercial-v2`  
Supabase project: Development only (`buvaukrdvsxvfynwyoku`)

## Rollback-only database regression

The SQL lifecycle probe passed all five assertions against Development using a synthetic organization, payment order, and active Starter monthly plan:

1. A failed attempt leaves the checkout order retryable.
2. A verified successful payment activates the subscription once.
3. Re-delivery of the identical provider event is idempotent.
4. A second distinct success event for an already-paid order does not extend the subscription period again or overwrite the original transaction reference.
5. Failed and successful provider events are retained in the billing event ledger.

The complete repeatable script is `supabase/tests/paymob_lifecycle_manual.sql`. It wraps all synthetic rows in `BEGIN` / `ROLLBACK`.

Post-test cleanup verification returned zero QA organizations, payment orders, billing events, and subscriptions.

## Historical limitation — superseded by completed hardening below

This paragraph records the original gap at the start of the workstream and is retained for audit history only. It is superseded by the duplicate-capture alert hardening, platform-owner review workspace, callback replay classification, and alert workflow guardrails documented below. The current Development implementation creates a dedicated alert for a distinct second capture and provides a platform-owner manual review workflow. It does **not** automatically initiate refunds. External Paymob Sandbox round-trip validation remains a separate requirement before live billing.

## External Sandbox test still blocked

No Paymob Sandbox credentials are configured in this Development environment, and no real provider checkout/callback round-trip was performed. The database test does not validate Paymob credentials, checkout rendering, provider HMAC delivery, payment-method behavior, or provider-side declines. Keep `PAYMOB_MODE=test`; do not enable live mode.

No Production data, schema, payment configuration, or deployment was changed.

## Duplicate-capture alert hardening — 2026-12-01

- Added Development migration `20261201003506_detect_paymob_duplicate_charges.sql` and committed the same migration to `commercial-v2`.
- A distinct second successful transaction against an already-succeeded payment order is now recorded as `duplicate_charge_detected` in `billing_events` and creates one row in `paymob_duplicate_charge_alerts` with status `requires_review`.
- The processor returns `duplicate_charge=true`, an alert ID, and `action_required=manual_reconciliation`; it does not extend the subscription again or replace the original captured transaction ID.
- The alert table has RLS enabled, no direct SELECT privilege for `anon` or `authenticated`, and service-role-only table access. No public customer-facing access or automatic refund action is exposed.
- Development rollback regression: **6/6 PASS** — failed-attempt retry, first success activation, repeated-event idempotency, second-capture alert creation, preservation of original payment/subscription, and billing-event classification.
- Post-test cleanup verification: **0** QA organizations, payment orders, billing events, and duplicate-charge alerts remain.
- This is a manual reconciliation alert only. A refund still requires an authorized operator to reconcile the provider dashboard and initiate the provider-supported refund process. Do not automate refunds or enable live mode until the Paymob refund API and approval controls are implemented and tested.
- External Paymob Sandbox credentials remain unconfigured; no real provider round-trip was tested. Production remains untouched.


## Platform-owner duplicate-charge review workspace — 2026-12-01

- Added a platform-owner-only review RPC surface and a dashboard section in the Mizan Doc portal.
- Platform owners can list alerts, record a manual Paymob refund request, or close an alert when no refund is required. Every decision requires a 5–500 character note and is written to `platform_audit_logs`.
- A refund can only be marked confirmed after entering the provider refund transaction reference, a positive amount not exceeding the duplicate capture, and a verification note. Database constraints require all provider refund evidence before status `refunded` is accepted.
- The workflow does not call Paymob or send money. Operators must first process the refund through the Paymob merchant dashboard/API and verify its successful result. No automatic refund or customer-visible refund claim is made.
- RPC functions check `auth.uid()` and `private.is_platform_owner()`; execute is revoked from PUBLIC/anon and granted only to authenticated users. The underlying alert table remains inaccessible to direct anon/authenticated table reads.
- Development rollback-only role/flow QA is being run before considering the frontend preview complete. Production remains untouched.


## Admin workflow regression after security hardening — 2026-12-01

- Added `supabase/tests/paymob_duplicate_alert_admin_manual.sql` for repeatable rollback-only Development validation.
- Post-hardening regression: **5/5 PASS** — platform-owner list access through a SECURITY INVOKER public RPC; manual review plus provider-referenced partial refund confirmation; audit trail writes; denial of direct authenticated table reads; non-owner denial; and rejection of a refunded state without provider evidence.
- SECURITY DEFINER implementations now reside in the non-exposed `private` schema with an `auth.uid()` and platform-owner guard. Public RPC endpoints are SECURITY INVOKER wrappers. The alert table has an explicit deny-all client policy as defense in depth.
- No Paymob API request or real refund was issued. Refund initiation remains a manual Paymob Dashboard/API step; the app records the verified provider reference only.


## Platform-admin RPC security follow-up — 2026-12-01

- Moved `admin_activate_subscription` implementation into `private` and retained a `SECURITY INVOKER` public RPC wrapper. Platform-owner guard, plan validation, manual activation semantics, and audit event are preserved.
- Rollback-only Development regression: **3/3 PASS**. Owner can activate a synthetic subscription and audit it; non-owner is denied; denied attempt creates no subscription.
- Supabase Security Advisor no longer reports any exposed SECURITY DEFINER functions for this workstream. The remaining leaked-password warning is an existing Free-plan setting and was not changed.


## Callback replay classification refinement — 2026-12-01

- A second callback event ID carrying the **same original captured transaction ID** is now classified as `subscription_payment_replayed` and does not create a duplicate-charge alert. Only a distinct provider transaction ID for an already-paid order creates a duplicate-charge alert.
- Updated Development rollback-only lifecycle regression: **7/7 PASS**, including the replay-vs-second-capture distinction.


## Callback replay versus second capture — 2026-12-01

- Hardened the payment processor so a callback repeating the original successful Paymob transaction ID is logged as `subscription_payment_replayed`, not a new duplicate capture.
- A distinct successful transaction ID against an already-paid order is logged as `duplicate_charge_detected` and creates a platform-owner alert. It does not extend the subscription or overwrite the original transaction reference.
- Rollback-only Development regression: **3/3 PASS** — original transaction replay classification; distinct second capture alert with unchanged subscription period; and retention of both provider events.
- Repeatable test: `supabase/tests/paymob_callback_replay_vs_duplicate_charge_manual.sql`.

- Additional independent regression `supabase/tests/paymob_callback_replay_vs_duplicate_charge_manual.sql`: **3/3 PASS** for original-transaction replay classification, second distinct capture alert/no extension, and retention of both provider events.


## Alert workflow guardrails — 2026-12-01

- Additional rollback-only Development regression: **4/4 PASS**. Invalid status transitions, short review notes, confirming before a refund request, and refund amounts exceeding the duplicate charge are rejected.
- Repeatable test: `supabase/tests/paymob_duplicate_alert_guardrails_manual.sql`.
