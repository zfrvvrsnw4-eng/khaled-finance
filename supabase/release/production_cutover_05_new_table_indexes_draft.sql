-- MIZAN DOC — PRODUCTION CUTOVER PHASE 05: NEW-TABLE INDEXES
-- DRAFT ONLY. NOT EXECUTED.
-- Index definitions are taken from the live Development pg_indexes catalog.
-- Apply after Phase 04 on an isolated restored Production clone.

begin;
set local lock_timeout='10s';
set local statement_timeout='5min';

do $guard$
begin
  if to_regclass('public.organization_invitations') is null
     or to_regclass('public.project_owner_capital_movements') is null
     or to_regclass('public.settlement_owner_capital_snapshots') is null
     or to_regclass('public.project_owner_capital_closure_payments') is null
     or to_regclass('public.unit_sale_refunds') is null
     or to_regclass('public.unit_sale_cancellations') is null
     or to_regclass('public.unit_reservation_deposit_application_reversals') is null
     or to_regclass('public.unit_sale_reservation_links') is null
     or to_regclass('public.commercial_product_categories') is null
     or to_regclass('public.commercial_products') is null
     or to_regclass('public.commercial_warehouses') is null
     or to_regclass('public.commercial_stock_movements') is null
     or to_regclass('public.subscription_payment_orders') is null
     or to_regclass('public.paymob_duplicate_charge_alerts') is null then
    raise exception 'Phase 05 aborted: Phase 04 table missing';
  end if;
end;
$guard$;

create index organization_invitations_accepted_by_idx on public.organization_invitations(accepted_by);
create index organization_invitations_email_expiry_idx on public.organization_invitations(invite_email,expires_at)
  where accepted_at is null and revoked_at is null;
create index organization_invitations_invited_by_idx on public.organization_invitations(invited_by);
create unique index organization_invitations_one_pending_email on public.organization_invitations(organization_id,invite_email)
  where accepted_at is null and revoked_at is null;

create index project_owner_capital_movements_journal_fk_idx on public.project_owner_capital_movements(organization_id,journal_entry_id);
create unique index project_owner_capital_movements_one_reversal_uidx on public.project_owner_capital_movements(organization_id,reversal_of_movement_id)
  where reversal_of_movement_id is not null;
create index project_owner_capital_movements_project_date_idx on public.project_owner_capital_movements(organization_id,project_id,effective_date,created_at);

create index settlement_owner_capital_snapshots_project_date_idx on public.settlement_owner_capital_snapshots(organization_id,project_id,cutoff_date);
create unique index settlement_owner_capital_snapshots_settlement_key on public.settlement_owner_capital_snapshots(organization_id,settlement_id);

create index project_owner_capital_closure_payments_account_fk_idx on public.project_owner_capital_closure_payments(organization_id,account_id);
create index project_owner_capital_closure_payments_closure_idx on public.project_owner_capital_closure_payments(organization_id,closure_id,status);
create index project_owner_capital_closure_payments_journal_fk_idx on public.project_owner_capital_closure_payments(organization_id,journal_entry_id);
create index project_owner_capital_closure_payments_reversal_fk_idx on public.project_owner_capital_closure_payments(organization_id,reversal_journal_entry_id);
create index project_owner_capital_closure_payments_transaction_fk_idx on public.project_owner_capital_closure_payments(organization_id,transaction_id);

create index unit_sale_refunds_org_account_idx on public.unit_sale_refunds(organization_id,account_id);
create index unit_sale_refunds_org_receipt_idx on public.unit_sale_refunds(organization_id,receipt_id);
create index unit_sale_refunds_org_reversal_entry_idx on public.unit_sale_refunds(organization_id,reversal_journal_entry_id);
create index unit_sale_refunds_org_sale_idx on public.unit_sale_refunds(organization_id,sale_id);
create index unit_sale_refunds_org_transaction_idx on public.unit_sale_refunds(organization_id,transaction_id);
create index unit_sale_refunds_sale_id_idx on public.unit_sale_refunds(sale_id);

create index unit_sale_cancellations_org_id_idx on public.unit_sale_cancellations(organization_id);
create index unit_sale_cancellations_org_sale_idx on public.unit_sale_cancellations(organization_id,sale_id);

create index unit_reservation_deposit_app_reversal_org_app_idx on public.unit_reservation_deposit_application_reversals(organization_id,application_id);
create index unit_reservation_deposit_app_reversal_org_journal_idx on public.unit_reservation_deposit_application_reversals(organization_id,reversal_journal_entry_id);

create index unit_sale_reservation_links_org_reservation_idx on public.unit_sale_reservation_links(organization_id,reservation_id);
create index unit_sale_reservation_links_org_sale_idx on public.unit_sale_reservation_links(organization_id,sale_id);

create unique index commercial_product_categories_name_uq on public.commercial_product_categories(
  organization_id,lower(name),coalesce(parent_id,'00000000-0000-0000-0000-000000000000'::uuid)
);
create index commercial_product_categories_parent_org_idx on public.commercial_product_categories(organization_id,parent_id);

create unique index commercial_products_barcode_uq on public.commercial_products(organization_id,barcode)
  where barcode is not null and length(trim(barcode))>0;
create index commercial_products_category_org_idx on public.commercial_products(organization_id,category_id);
create index commercial_products_org_name_idx on public.commercial_products(organization_id,product_name);
create unique index commercial_products_sku_uq on public.commercial_products(organization_id,lower(sku))
  where sku is not null and length(trim(sku))>0;

create unique index commercial_warehouses_name_uq on public.commercial_warehouses(
  organization_id,coalesce(project_id,'00000000-0000-0000-0000-000000000000'::uuid),lower(warehouse_name)
);
create index commercial_warehouses_project_idx on public.commercial_warehouses(organization_id,project_id,is_active);

create index commercial_stock_movements_created_by_idx on public.commercial_stock_movements(created_by);
create index commercial_stock_movements_lookup_idx on public.commercial_stock_movements(organization_id,product_id,warehouse_id,movement_date,created_at);
create index commercial_stock_movements_project_org_idx on public.commercial_stock_movements(organization_id,project_id);
create index commercial_stock_movements_warehouse_org_idx on public.commercial_stock_movements(organization_id,warehouse_id);

create index subscription_payment_orders_created_by_idx on public.subscription_payment_orders(created_by);
create unique index subscription_payment_orders_one_pending_per_org_idx on public.subscription_payment_orders(organization_id)
  where status='pending';
create index subscription_payment_orders_org_created_idx on public.subscription_payment_orders(organization_id,created_at desc);
create index subscription_payment_orders_plan_id_idx on public.subscription_payment_orders(plan_id);

create index paymob_duplicate_alerts_order_idx on public.paymob_duplicate_charge_alerts(payment_order_id);
create index paymob_duplicate_alerts_org_status_idx on public.paymob_duplicate_charge_alerts(organization_id,status,detected_at desc);
create unique index paymob_duplicate_alerts_refund_tx_uidx on public.paymob_duplicate_charge_alerts(provider_refund_transaction_id)
  where provider_refund_transaction_id is not null;
create index paymob_duplicate_charge_alerts_resolved_by_idx on public.paymob_duplicate_charge_alerts(resolved_by);

commit;
