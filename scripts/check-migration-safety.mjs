import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

const directory = "supabase/migrations";
const exactSuffixes = [
  "secure_organization_invitations.sql",
  "separate_platform_owner_and_support_privileges.sql",
  "optimize_invitation_policy_and_indexes.sql",
  "user_profiles_self_read_policy.sql",
  "move_tenant_financial_rpc_implementations_to_private.sql",
  "restrict_direct_financial_dml.sql",
  "enforce_subscription_access_on_financial_data.sql",
  "separate_accountant_operator_permissions.sql",
  "grant_scoped_master_data_updates.sql",
  "secure_unit_reservation_status_trigger.sql",
  "disable_legacy_non_idempotent_transaction_rpc.sql",
  "secure_unit_sale_status_trigger.sql",
  "preserve_distinct_organization_roles.sql",
  "align_unit_sale_insert_roles.sql",
  "grant_people_profile_updates.sql",
  "keep_active_agreements_open_ended.sql",
  "fix_project_closure_capital_funding.sql",
  "add_owner_only_manual_subscription_activation.sql",
  "configure_paid_tiers_and_enforce_plan_limits.sql",
  "allow_trial_owner_bootstrap_before_subscription.sql",
  "run_project_plan_guard_after_tenant_assignment.sql",
  "enforce_investment_and_real_estate_plan_features.sql",
  "add_paymob_subscription_checkout_and_payment_ledger.sql",
  "accept_delayed_verified_paymob_payment_callbacks.sql",
  "prevent_duplicate_pending_subscription_checkouts.sql",
  "keep_failed_paymob_attempts_retryable_until_expiry.sql",
  "optimize_subscription_payment_order_rls_and_indexes.sql",
  "harden_paymob_payment_processor_search_path.sql",
];

const selected = readdirSync(directory)
  .filter((name) =>
    name.endsWith(".sql") &&
    (name.includes("commercial") ||
      exactSuffixes.some((suffix) => name.endsWith(suffix)) ||
      /harden_.*_rpc_exposure\.sql$/.test(name))
  )
  .sort();

console.log(`Checking ${selected.length} commercial/security migrations:`);
for (const name of selected) console.log(` - ${name}`);

if (selected.length < 13) {
  throw new Error("Expected at least 13 control-plane and critical security migrations.");
}

const failures = [];
for (const name of selected) {
  const sql = readFileSync(join(directory, name), "utf8");
  if (!/^\s*begin\s*;/im.test(sql)) failures.push(`${name}: missing BEGIN;`);
  if (!/^\s*commit\s*;/im.test(sql)) failures.push(`${name}: missing COMMIT;`);
  if (/\bdrop\s+(?:table|schema)\b|\btruncate\b|\bdelete\s+from\s+public\./i.test(sql)) {
    failures.push(`${name}: destructive SQL detected`);
  }
}

if (failures.length) {
  console.error(failures.join("\n"));
  process.exit(1);
}

console.log("Migration safety checks passed.");
