# Paymob subscription checkout (Development)

This integration is deployed only to the isolated Supabase Development project. It is intentionally locked to Paymob test mode.

## Required Edge Function secrets

Set these in Supabase Dashboard → Edge Functions → Secrets for the Development project only:

- `PAYMOB_SECRET_KEY`: the Paymob test secret key
- `PAYMOB_PUBLIC_KEY`: the matching Paymob test public key
- `PAYMOB_INTEGRATION_IDS`: comma-separated numeric EGP online integration IDs from the same test account (or use `PAYMOB_INTEGRATION_ID` when there is only one)
- `PAYMOB_HMAC_SECRET`: the transaction callback HMAC secret
- `PAYMOB_MODE`: `test`

Supabase provides `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` to Edge Functions. Do not add those values to this file, GitHub, browser code, or chat.

## Paymob callback URL

Configure the Transaction Processed Callback URL in the Paymob test integration as:

`https://buvaukrdvsxvfynwyoku.supabase.co/functions/v1/paymob-webhook`

The checkout function also sends this URL in each payment intention's `notification_url`.

## Payment flow and safeguards

1. An authenticated organization owner selects an active paid plan.
2. The Edge Function verifies organization ownership and the current plan price from the database.
3. A pending payment order is created server-side; only one pending checkout is allowed per organization.
4. The Paymob Intention API creates a hosted Unified Checkout session.
5. The webhook verifies Paymob's transaction HMAC-SHA512, test/live environment, integration ID, transaction status, captured/standalone status, amount, currency, and Paymob order ID.
6. A database RPC processes the verified event idempotently and activates/extends the subscription in one transaction.
7. The browser redirect is never treated as proof of payment.

## Important operating limits

- This is a prepaid monthly/yearly subscription flow. Automatic card charging/recurring billing is not enabled.
- Renewing the same active plan extends the current paid period. Changing plans is blocked until the current paid period ends.
- Refund handling and automated renewal reminders are not part of this first integration stage.
- Keep `PAYMOB_MODE=test` until end-to-end sandbox tests pass and production activation is separately approved.
- Never paste Paymob secrets into GitHub or chat.


## Verified status on 2026-11-30

- The Development checkout function is ACTIVE at version 10 with JWT verification enabled.
- The Development webhook is ACTIVE at version 6. JWT verification is disabled for this provider callback; the handler verifies the Paymob HMAC-SHA512 signature before processing the event.
- The checkout UI now explains pending sessions and failed attempts that still have a valid Paymob session.
- Paymob test credentials are not configured in the Development project yet. No sandbox end-to-end payment has been run.
- No real payment has been performed. Do not change `PAYMOB_MODE` to `live` as part of setup or testing.

## Sandbox acceptance checklist

Run only after the test credentials have been added directly in Supabase Edge Function Secrets. Use a dedicated test organization and a non-production Paymob account.

- [ ] Successful captured/standalone payment activates the selected plan once.
- [ ] Declined payment does not activate or extend a subscription.
- [ ] Pending payment does not activate a subscription.
- [ ] Failed attempt can be retried safely using the still-open Paymob checkout.
- [ ] Delayed verified success after a failure activates the subscription once.
- [ ] Repeated callback for the same transaction is idempotent.
- [ ] Wrong amount, currency, Paymob order ID, or integration ID is rejected.
- [ ] Invalid or modified HMAC is rejected.
- [ ] Expired checkout cannot be treated as payable.
- [ ] A second distinct successful transaction for an already-succeeded order is escalated for manual duplicate-charge review; it must not extend the subscription a second time.
- [ ] The browser return URL without a verified webhook does not activate the subscription.

Record the Paymob test transaction reference and the matching redacted payment-order/billing-event evidence for every scenario. Do not use actual customer cards or real money in this test stage.

## Live-payment release gate

Live processing must remain disabled until the sandbox checklist passes, the duplicate-charge/refund operating procedure is staffed, the live integration and HMAC secrets are configured directly in the Production Supabase project, and a separate written Production release approval is recorded. Never store secrets in this repository.


## Duplicate-charge review and refund recording

The Mizan Doc platform-owner dashboard lists duplicate-capture alerts. Review decisions are audited. A platform owner may record that a refund request was manually submitted through the Paymob merchant dashboard, then record the refund transaction reference and amount only after verifying Paymob reports success. This dashboard does **not** initiate refunds itself.

Paymob's documented refund API is `https://accept.paymob.com/api/acceptance/void_refund/refund`; it requires a secret-key Token authorization header, the original transaction ID, and the refund amount in cents. Use the official [Paymob Refund API documentation](https://developers.paymob.com/paymob-docs/developers/manage-payment-apis/refund). Never send live refunds from Development.


## Platform-owner duplicate-capture review

The platform-owner dashboard provides a review queue for duplicate-capture alerts. It records review decisions and can record a refund transaction reference and amount only after a human verifies successful processing in Paymob. The application does not initiate the refund itself and does not infer a refund from a request being submitted. The manual regression test is `supabase/tests/paymob_duplicate_alert_admin_manual.sql` (rollback-only, Development only).
