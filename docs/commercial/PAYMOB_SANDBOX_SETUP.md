# Paymob Sandbox setup — Development only

Purpose: configure a provider test environment for Mizan Doc without enabling real collection.

## Safety boundary

- Use the Paymob **Sandbox/test** account and its test credentials only.
- Configure secrets only in the Supabase **Development** project `buvaukrdvsxvfynwyoku`.
- Keep `PAYMOB_MODE` set to `test`. The checkout function explicitly rejects any other mode until a separately approved production release.
- Never paste credentials into ChatGPT, GitHub issues, source files, frontend variables, screenshots, or SQL.
- Do not configure these values in the Production Supabase project.

## Exact Edge Function secret names

Open Supabase Dashboard → project `khaled-finance` (Development) → Edge Functions → Secrets, then add:

| Name | Value from Paymob Sandbox |
|---|---|
| `PAYMOB_SECRET_KEY` | Sandbox Secret Key used by the Paymob Intention API |
| `PAYMOB_PUBLIC_KEY` | Sandbox Public Key used by Unified Checkout |
| `PAYMOB_INTEGRATION_IDS` | Sandbox card/payment integration ID; multiple IDs may be comma-separated |
| `PAYMOB_HMAC_SECRET` | HMAC secret used to verify transaction callbacks |
| `PAYMOB_MODE` | Literal value `test` |

`PAYMOB_INTEGRATION_ID` (singular) is also accepted by the current code if only one integration is used. Prefer the plural name above. The Supabase URL, publishable/anon key, and service-role/secret key are Supabase-provided Edge Function environment values; do not copy them into the browser or replace them with Paymob values.

## Callback endpoint

Configure the Paymob Sandbox transaction notification URL, if the Sandbox dashboard requires a static callback, as:

`https://buvaukrdvsxvfynwyoku.supabase.co/functions/v1/paymob-webhook`

The checkout function also sends this same endpoint as the per-intention `notification_url`. Paymob must include the transaction HMAC in the callback query string; the webhook verifies it using `PAYMOB_HMAC_SECRET`.

## Before running the end-to-end test

1. Confirm all five names exist in the Development Edge Function secrets list. Do not copy or expose their values in tickets or chat.
2. Confirm the Paymob account is Sandbox/test and the integration IDs belong to that same Sandbox account.
3. Confirm `PAYMOB_MODE=test` exactly.
4. Redeploy/restart the two Edge Functions only if the Supabase dashboard indicates secret changes require it; do not change their source or JWT settings for this setup.
5. Use a dedicated test organization and a non-production test identity. Never use a customer organization or real payment details.

## Required provider test matrix

- Successful captured payment activates the selected subscription once.
- Declined/failed payment leaves the order retryable according to the existing expiry rules.
- Pending payment does not activate a subscription.
- Delayed verified success activates once, provided the callback is authentic and amounts match.
- Replayed callback for the same Paymob transaction does not extend the subscription or create a duplicate-charge alert.
- A distinct second successful transaction for the same already-paid order creates a platform-owner duplicate-charge alert and does not extend the subscription again.
- Wrong amount, currency, integration ID, order reference, or invalid HMAC is rejected.
- An authorization-only event does not activate the subscription before capture/standalone success.
- Expired checkout sessions cannot be used to create a new valid payment.

Record only test order IDs, provider test transaction IDs, expected/actual status, and sanitized outcomes in the test report. Never record API keys, HMAC secrets, card numbers, or CVVs.

## Completion criteria

Sandbox setup is not considered verified until at least one real Sandbox checkout and provider callback round-trip succeeds, the callback HMAC is validated, the subscription is activated once, and replay/negative cases pass. Database rollback tests alone do not satisfy this requirement.

**This guide does not authorize live payments or Production changes.**