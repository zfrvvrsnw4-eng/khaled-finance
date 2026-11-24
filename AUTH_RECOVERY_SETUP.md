# Mizan Doc — Auth Recovery Setup

This checklist applies to the isolated Supabase development project only:

- Project name: `khaled-finance-commercial-dev`
- Project ref: `buvaukrdvsxvfynwyoku`
- Preview origin: `https://commercial-v2.khaled-finance.pages.dev`

Do not apply these steps to the production Supabase project as part of preview testing.

## 1. Allow the preview redirect

In Supabase Dashboard for the development project:

1. Open **Authentication → URL Configuration**.
2. Keep the project's **Site URL** set to the intended canonical app URL for that environment. Do not replace a production Site URL with a temporary preview URL.
3. Add this exact URL to **Redirect URLs**:

   `https://commercial-v2.khaled-finance.pages.dev`

4. Add local development origins only if they are actually used, such as `http://localhost:5173`.

The frontend calls `resetPasswordForEmail(email, { redirectTo: window.location.origin })`, so the redirect origin must be allow-listed.

## 2. Verify the recovery email template

Open **Authentication → Email Templates → Reset Password**.

- Keep the action link using Supabase's `{{ .ConfirmationURL }}` variable.
- Ensure the template clearly says that the recipient can ignore the message if they did not request a password reset.
- Do not place service-role keys, access tokens, or other secrets in the template.

## 3. Configure email delivery before real users

The built-in email sender is suitable for limited development/testing, not a production launch. Configure a verified SMTP provider and sender identity in the development project first. Verify sender-domain authentication and delivery to both inbox and spam folders.

## 4. End-to-end acceptance test

Use a dedicated test account in the development project. Do not use a real customer's account.

1. Request a reset for the test account.
2. Confirm the email arrives and the link opens the preview origin.
3. Set a new password of at least 8 characters and confirm it matches.
4. Verify the UI reports success and returns to sign-in.
5. Sign in with the new password.
6. Verify the old password no longer works.
7. Re-open the same recovery link and verify the app presents the invalid/expired-link message.
8. Request another link and verify the flow works again.

## Current implementation status

- Forgot-password request form is implemented.
- Recovery event handling and new-password form are implemented.
- Password confirmation and minimum-length validation are implemented.
- Invalid/expired recovery links have a recovery path.
- Automated frontend build and migration-safety checks passed for the current branch commit.

The flow is **not production-verified** until the development project's redirect allow-list and email delivery are configured and the end-to-end test above passes.
