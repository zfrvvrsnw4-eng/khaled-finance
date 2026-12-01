# Mizan Doc — Supabase Advisor Snapshot (2026-12-01)

Read-only advisor checks on Development and Production. No database changes were made.

## Development project

- Security advisor: 1 WARN — Auth leaked-password protection disabled.
- Health advisor: 0 findings.
- Remediation: enable leaked-password protection in Supabase Auth password security settings when available for the project's plan/configuration:
  https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection

## Production project

- Security advisor: 14 WARN findings — authenticated users can execute SECURITY DEFINER functions in the exposed public schema.
- Health advisor: 0 findings.
- The 14 functions are inventoried in docs/MIZAN_DOC_PRODUCTION_RPC_PORT_INVENTORY_2026-12-01.md.
- This is an expected but unresolved legacy architecture issue. The functions currently depend on the legacy global user_profiles role resolver and do not provide organization-scoped authorization.
- Do not silence the warnings by blindly revoking frontend-required RPCs. Port each business function to a tenant-aware private SECURITY DEFINER implementation, retain SECURITY INVOKER public wrappers with the exact frontend signatures, and verify the grants. For current_user_role(), retain a SECURITY INVOKER public wrapper delegating to the private organization-aware resolver.
- Once the Production-specific port is applied to a restored clone, rerun advisors and verify the authenticated SECURITY DEFINER count in public is zero (or explicitly justify any remaining exception).

## Other release notes

- Production row counts were rechecked and remain unchanged: user_profiles 2, accounts 7, projects 4, transactions 9, journal_entries 13, journal_lines 26.
- Existing owner/operator identities were not modified.
- Paymob checkout remains intentionally unavailable in the customer UI. The phone field and button remain visible, with the button disabled and clearly labeled as coming soon. No checkout request is made from that disabled button.
- Advisor checks do not replace restored-clone integration testing, backup/restore rehearsal, or the tenant-crossing negative test suite.
