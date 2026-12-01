# Mizan Doc — Edge Function Release Matrix

Date: 2026-12-01
Branch: `commercial-v2`
Status: release planning only; no Production Edge Function deployed.

## Observed live state

| Environment | Function | Live status | Decision |
|---|---|---:|---|
| Development | `send-organization-invitation` | ACTIVE v11 | Not required by current frontend invite flow; invitations are created through authenticated RPC and shared manually using copied instructions. |
| Development | `create-paymob-checkout` | ACTIVE v23 | Deferred. Frontend checkout entry point is now disabled and the client no longer invokes this function. |
| Development | `paymob-webhook` | ACTIVE v19 | Deferred with Paymob. Keep disabled/unpublished in Production until payment launch is explicitly approved. |
| Production | all | none | Confirmed by Supabase Edge Function inventory. |

## Current frontend behavior verified in `src/CommercialPortal.tsx`

- Organization invitation creation calls `create_organization_invitation` RPC.
- Invitation acceptance calls `accept_organization_invitation` RPC.
- Invitation revocation calls `revoke_organization_invitation` RPC.
- The user copies invitation details and shares them manually. The current frontend does not invoke `send-organization-invitation`.
- Paymob checkout previously invoked `create-paymob-checkout`; this call and its phone input/state have now been removed from the launch UI.
- Plan selection remains visible for comparison. The checkout button is disabled and clearly says electronic payment will be available after launch.
- Manual subscription activation remains an explicit platform-admin operation with a required note. It is not represented as an electronic payment.

## Production release rules

1. Do not deploy any Paymob function for the initial launch.
2. Do not add Paymob secrets to Production as part of this cutover.
3. Do not create payment orders or mark pending/failed payments as paid.
4. Do not deploy the invitation-email function unless the product decision changes from manual share to email delivery. If later enabled, verify the exact Production Pages origin in CORS allow-list and configure the mail provider secrets through Supabase secrets; never commit secrets.
5. Before deploying any Edge Function, compare its checked-in source against the live Development function and record the exact source hash/version.
6. Production function deployment is a separate gated release after the Production schema/control plane and Auth configuration are validated on a restored clone.

## Required before later Paymob activation

- Confirm merchant acquiring configuration and complete a successful sandbox card payment.
- Deploy checkout and webhook functions to a dedicated test environment first.
- Verify HMAC rejection, wrong integration rejection, wrong currency/amount rejection, delayed success callbacks, duplicate callback replay, duplicate charge alerts, refund confirmation, and idempotent subscription activation.
- Keep live mode blocked until explicit approval and a successful full sandbox cycle.


## Production deployment addendum — 2026-12-01

The earlier statement that Production had no Edge Functions is superseded.

| Environment | Function | Current status | Runtime gate |
|---|---|---:|---|
| Production | `send-organization-invitation` | ACTIVE | Frontend does not call it; email delivery still requires mail-provider secrets and has not been verified. |
| Production | `create-paymob-checkout` | ACTIVE | Checkout UI remains disabled, paid plans are inactive, and no Paymob sandbox round-trip has been verified. |
| Production | `paymob-webhook` | ACTIVE | JWT verification is disabled by design; provider HMAC validation remains mandatory. No live payment mode is enabled. |

These functions were deployed from the reviewed Development sources. Deployment does not mean payment collection or email delivery is operational. Do not enable the checkout UI, add live Paymob credentials, or rely on invitation email delivery until the required secrets and end-to-end provider tests are verified. The manual invitation-sharing flow remains the current frontend behavior.
