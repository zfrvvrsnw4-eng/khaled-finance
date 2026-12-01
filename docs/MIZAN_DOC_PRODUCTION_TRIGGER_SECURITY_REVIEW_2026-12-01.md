# Production SECURITY DEFINER Trigger Review — 2026-12-01

Read-only review of Production project `vfjplrmaduoxhgpcwtsr`.

Three user-table triggers currently call SECURITY DEFINER functions. None of the three function definitions contains an `organization_id` or `org_id` guard.

| Trigger | Table | Function | Concern |
|---|---|---|---|
| `allocate_unit_receipt_installments` | `unit_sale_receipts` | `allocate_unit_receipt_to_installments()` | Allocates a receipt across installments belonging to the sale. It trusts the new receipt's sale linkage and has no explicit tenant boundary check. |
| `protect_user_profile_role_trigger` | `user_profiles` | `protect_user_profile_role()` | Uses the global `current_user_role()` resolver to decide whether a role change is allowed. Must become organization-membership-aware without breaking owner-managed roles. |
| `trg_convert_reservation_on_unit_sale` | `unit_sales` | `convert_active_reservations_on_unit_sale()` | Converts an active reservation and moves deposit amounts into sale receipts/journals; relies on global role resolution and has no explicit tenant boundary check. |

## Required treatment
- Preserve all three business behaviors.
- Add tenant-aware ownership checks using the owning organization of the affected sale, reservation, project, and financial records.
- Ensure trigger logic rejects cross-organization foreign-key substitutions even when the caller has a valid role in a different organization.
- Test rollback behavior and journal balance after trigger failures.
- Do not disable or drop these triggers as a shortcut.
- Do not apply changes to Production before an isolated restored-clone rehearsal and explicit release approval.
