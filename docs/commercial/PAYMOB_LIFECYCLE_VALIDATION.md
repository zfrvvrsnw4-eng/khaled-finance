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

## Important limitation / unresolved duplicate-charge handling

The database prevents a second distinct successful transaction for the same already-paid order from extending the subscription twice. However, it currently records that distinct event as another generic successful billing event and returns a duplicate result; it does not yet create a dedicated duplicate-charge alert, automatically initiate a refund, or expose a refund workflow. A real second capture must therefore be detected and reconciled operationally before live billing is enabled.

## External Sandbox test still blocked

No Paymob Sandbox credentials are configured in this Development environment, and no real provider checkout/callback round-trip was performed. The database test does not validate Paymob credentials, checkout rendering, provider HMAC delivery, payment-method behavior, or provider-side declines. Keep `PAYMOB_MODE=test`; do not enable live mode.

No Production data, schema, payment configuration, or deployment was changed.
