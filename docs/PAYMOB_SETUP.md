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
