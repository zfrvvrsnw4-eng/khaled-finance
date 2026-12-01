-- MIZAN DOC — PRODUCTION CUTOVER PHASE 04: NEW TENANT TABLES
-- DRAFT ONLY. NOT EXECUTED.
-- Based on the live Development table catalog and source migration constraints.
-- Apply only after phases 01-03 on an isolated restored Production clone.
-- This phase creates tables only; RLS, policies, indexes, triggers and RPC grants
-- are handled in a separately reviewed security phase.
-- No Development rows are copied.

begin;
set local lock_timeout = '10s';
set local statement_timeout = '5min';

do $phase04_guard$
begin
  if to_regclass('public.organizations') is null
     or to_regclass('public.organization_members') is null
     or to_regclass('public.subscriptions') is null
     or to_regclass('public.accounts') is null
     or to_regclass('public.projects') is null
     or to_regclass('public.journal_entries') is null
     or to_regclass('public.transactions') is null
     or to_regclass('public.project_settlements') is null
     or to_regclass('public.project_closures') is null
     or to_regclass('public.unit_sales') is null
     or to_regclass('public.unit_sale_receipts') is null
     or to_regclass('public.unit_reservations') is null
     or to_regclass('public.unit_reservation_deposit_applications') is null
     or to_regclass('public.subscription_plans') is null then
    raise exception 'Phase 04 aborted: required Phase 01-03 dependency missing';
  end if;

  if (select count(*) from information_schema.columns
      where table_schema='public' and column_name='organization_id'
        and table_name = any(array[
          'accounts','agreements','audit_logs','journal_entries','journal_lines',
          'party_loss_ledger','party_loss_recovery_links','people','project_closure_payments',
          'project_closures','project_cost_entries','project_settlements','project_units',
          'projects','settlement_agreement_snapshots','settlement_allocations',
          'settlement_payments','transaction_audit_log','transactions',
          'unit_installment_allocations','unit_installments',
          'unit_reservation_deposit_applications','unit_reservation_deposit_refunds',
          'unit_reservation_deposits','unit_reservations','unit_sale_receipts','unit_sales'
        ])) <> 27 then
    raise exception 'Phase 04 aborted: all 27 legacy tables must have tenant scope first';
  end if;

  if exists (
    select 1 from information_schema.tables
    where table_schema='public' and table_name = any(array[
      'organization_invitations','project_owner_capital_movements',
      'settlement_owner_capital_snapshots','project_owner_capital_closure_payments',
      'unit_sale_refunds','unit_sale_cancellations',
      'unit_reservation_deposit_application_reversals','unit_sale_reservation_links',
      'commercial_product_categories','commercial_products','commercial_warehouses',
      'commercial_stock_movements','subscription_payment_orders',
      'paymob_duplicate_charge_alerts'
    ])
  ) then
    raise exception 'Phase 04 aborted: one or more target tables already exist; reconcile partial state';
  end if;
end;
$phase04_guard$;

create table public.organization_invitations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  invite_email text not null check (invite_email = lower(trim(invite_email))),
  role text not null check (role in ('accountant','operator','viewer')),
  invited_by uuid not null references auth.users(id) on delete restrict,
  expires_at timestamptz not null default (now() + interval '7 days'),
  accepted_at timestamptz,
  accepted_by uuid references auth.users(id) on delete restrict,
  revoked_at timestamptz,
  created_at timestamptz not null default now(),
  check (expires_at > created_at),
  check ((accepted_at is null) = (accepted_by is null))
);

create table public.project_owner_capital_movements (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  project_id uuid not null,
  movement_type text not null check (movement_type in ('opening_balance','contribution','withdrawal','reversal')),
  amount numeric not null check (amount > 0),
  signed_amount numeric not null check (signed_amount <> 0),
  effective_date date not null,
  description text,
  request_id uuid not null,
  reversal_of_movement_id uuid,
  journal_entry_id uuid not null,
  created_by uuid not null,
  created_at timestamptz not null default now(),
  posted_at timestamptz not null default now(),
  constraint project_owner_capital_movements_project_fkey
    foreign key (organization_id,project_id) references public.projects(organization_id,id) on delete restrict,
  constraint project_owner_capital_movements_journal_fkey
    foreign key (organization_id,journal_entry_id) references public.journal_entries(organization_id,id) on delete restrict,
  constraint project_owner_capital_movements_reversal_fkey
    foreign key (organization_id,reversal_of_movement_id) references public.project_owner_capital_movements(organization_id,id) on delete restrict,
  constraint project_owner_capital_movements_request_key unique (organization_id,request_id),
  constraint project_owner_capital_movements_org_id_key unique (organization_id,id),
  constraint project_owner_capital_movements_journal_key unique (journal_entry_id),
  constraint project_owner_capital_movements_sign_check check (
    (movement_type in ('opening_balance','contribution') and signed_amount=amount)
    or (movement_type='withdrawal' and signed_amount=-amount)
    or movement_type='reversal'
  ),
  constraint project_owner_capital_movements_reversal_type_check check (
    (movement_type='reversal' and reversal_of_movement_id is not null)
    or (movement_type<>'reversal' and reversal_of_movement_id is null)
  )
);

create table public.settlement_owner_capital_snapshots (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  settlement_id uuid not null,
  project_id uuid not null,
  cutoff_date date not null,
  owner_capital_amount numeric not null check (owner_capital_amount>=0),
  investor_capital_total numeric not null check (investor_capital_total>=0),
  owner_participation_pct numeric not null check (owner_participation_pct between 0 and 100),
  investor_pool_pct numeric not null check (investor_pool_pct between 0 and 100),
  profit_distribution_method text not null,
  loss_distribution_method text not null,
  created_at timestamptz not null default now(),
  constraint settlement_owner_capital_snapshots_org_id_key unique (organization_id,id),
  constraint settlement_owner_capital_snapshots_settlement_fkey
    foreign key (organization_id,settlement_id) references public.project_settlements(organization_id,id) on delete restrict,
  constraint settlement_owner_capital_snapshots_project_fkey
    foreign key (organization_id,project_id) references public.projects(organization_id,id) on delete restrict
);

create table public.project_owner_capital_closure_payments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  closure_id uuid not null,
  account_id uuid not null,
  amount numeric not null check (amount>0),
  payment_date timestamptz not null default now(),
  reference_number text,
  notes text,
  request_id uuid not null,
  transaction_id uuid not null,
  journal_entry_id uuid not null,
  status text not null default 'completed' check (status in ('completed','reversed')),
  reversal_journal_entry_id uuid,
  reversed_at timestamptz,
  reversed_by uuid,
  reversal_reason text,
  created_at timestamptz not null default now(),
  constraint project_owner_capital_closure_payments_org_id_key unique (organization_id,id),
  constraint project_owner_capital_closure_payments_request_key unique (organization_id,request_id),
  constraint project_owner_capital_closure_payments_transaction_key unique (transaction_id),
  constraint project_owner_capital_closure_payments_journal_key unique (journal_entry_id),
  constraint project_owner_capital_closure_payments_closure_fkey
    foreign key (organization_id,closure_id) references public.project_closures(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_account_fkey
    foreign key (organization_id,account_id) references public.accounts(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_transaction_fkey
    foreign key (organization_id,transaction_id) references public.transactions(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_journal_fkey
    foreign key (organization_id,journal_entry_id) references public.journal_entries(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_reversal_fkey
    foreign key (organization_id,reversal_journal_entry_id) references public.journal_entries(organization_id,id) on delete restrict,
  constraint project_owner_capital_closure_payments_reversed_fields_check check (
    (status='completed' and reversal_journal_entry_id is null and reversed_at is null and reversed_by is null and reversal_reason is null)
    or (status='reversed' and reversal_journal_entry_id is not null and reversed_at is not null and reversed_by is not null and reversal_reason is not null)
  )
);

create table public.unit_sale_refunds (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null,
  receipt_id uuid not null,
  account_id uuid not null,
  amount numeric(18,2) not null check (amount>0),
  refund_date timestamptz not null default now(),
  notes text,
  request_id uuid not null unique,
  transaction_id uuid not null,
  reversal_journal_entry_id uuid not null,
  created_by uuid not null default auth.uid(),
  created_at timestamptz not null default now(),
  organization_id uuid not null,
  constraint unit_sale_refunds_receipt_id_key unique(receipt_id),
  constraint unit_sale_refunds_sale_fk foreign key (organization_id,sale_id)
    references public.unit_sales(organization_id,id) on delete restrict,
  constraint unit_sale_refunds_receipt_fk foreign key (organization_id,receipt_id)
    references public.unit_sale_receipts(organization_id,id) on delete restrict,
  constraint unit_sale_refunds_account_fk foreign key (organization_id,account_id)
    references public.accounts(organization_id,id) on delete restrict,
  constraint unit_sale_refunds_transaction_fk foreign key (organization_id,transaction_id)
    references public.transactions(organization_id,id) on delete restrict,
  constraint unit_sale_refunds_reversal_entry_fk foreign key (organization_id,reversal_journal_entry_id)
    references public.journal_entries(organization_id,id) on delete restrict,
  constraint unit_sale_refunds_org_fk foreign key (organization_id)
    references public.organizations(id) on delete restrict
);

create table public.unit_sale_cancellations (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null unique,
  reason text not null check (length(btrim(reason))>=3),
  cancelled_at timestamptz not null default now(),
  request_id uuid not null unique,
  created_by uuid not null default auth.uid(),
  created_at timestamptz not null default now(),
  organization_id uuid not null,
  constraint unit_sale_cancellations_sale_fk foreign key (organization_id,sale_id)
    references public.unit_sales(organization_id,id) on delete restrict,
  constraint unit_sale_cancellations_org_fk foreign key (organization_id)
    references public.organizations(id) on delete restrict
);

create table public.unit_reservation_deposit_application_reversals (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null unique,
  amount numeric(18,2) not null check (amount>0),
  reversal_journal_entry_id uuid not null,
  request_id uuid not null unique,
  created_by uuid not null default auth.uid(),
  created_at timestamptz not null default now(),
  organization_id uuid not null,
  constraint unit_reservation_app_reversals_application_fk
    foreign key (organization_id,application_id)
    references public.unit_reservation_deposit_applications(organization_id,id) on delete restrict,
  constraint unit_reservation_app_reversals_journal_fk
    foreign key (organization_id,reversal_journal_entry_id)
    references public.journal_entries(organization_id,id) on delete restrict,
  constraint unit_reservation_app_reversals_org_fk
    foreign key (organization_id) references public.organizations(id) on delete restrict
);

create table public.unit_sale_reservation_links (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null unique,
  reservation_id uuid not null,
  organization_id uuid not null,
  created_at timestamptz not null default now(),
  constraint unit_sale_reservation_links_sale_fk
    foreign key (organization_id,sale_id) references public.unit_sales(organization_id,id) on delete restrict,
  constraint unit_sale_reservation_links_reservation_fk
    foreign key (organization_id,reservation_id) references public.unit_reservations(organization_id,id) on delete restrict,
  constraint unit_sale_reservation_links_org_fk
    foreign key (organization_id) references public.organizations(id) on delete restrict
);

create table public.commercial_product_categories (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  name text not null check (length(trim(name)) between 1 and 100),
  parent_id uuid,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint commercial_product_categories_org_id_key unique (organization_id,id),
  constraint commercial_product_categories_parent_org_fk
    foreign key (organization_id,parent_id)
    references public.commercial_product_categories(organization_id,id) on delete restrict
);

create table public.commercial_products (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  category_id uuid,
  sku text,
  barcode text,
  product_name text not null check (length(trim(product_name)) between 1 and 180),
  description text,
  base_unit text not null default 'قطعة' check (length(trim(base_unit)) between 1 and 30),
  track_stock boolean not null default true,
  purchase_price numeric not null default 0 check (purchase_price>=0),
  sale_price numeric not null default 0 check (sale_price>=0),
  reorder_level numeric not null default 0 check (reorder_level>=0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint commercial_products_org_id_key unique (organization_id,id),
  constraint commercial_products_category_org_fk
    foreign key (organization_id,category_id)
    references public.commercial_product_categories(organization_id,id) on delete restrict
);

create table public.commercial_warehouses (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  project_id uuid,
  warehouse_name text not null check (length(trim(warehouse_name)) between 1 and 120),
  code text,
  is_default boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint commercial_warehouses_org_id_key unique (organization_id,id),
  constraint commercial_warehouses_project_org_fk
    foreign key (organization_id,project_id)
    references public.projects(organization_id,id) on delete restrict
);

create table public.commercial_stock_movements (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  project_id uuid,
  product_id uuid not null,
  warehouse_id uuid not null,
  movement_type text not null check (movement_type in ('opening','purchase','sale','adjustment_in','adjustment_out','customer_return','supplier_return')),
  quantity numeric not null check (quantity>0),
  unit_cost numeric not null check (unit_cost>=0),
  movement_date timestamptz not null default now(),
  reference text,
  notes text,
  request_id uuid not null,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  constraint commercial_stock_movements_org_id_key unique (organization_id,id),
  constraint commercial_stock_product_org_fk
    foreign key (organization_id,product_id)
    references public.commercial_products(organization_id,id) on delete restrict,
  constraint commercial_stock_warehouse_org_fk
    foreign key (organization_id,warehouse_id)
    references public.commercial_warehouses(organization_id,id) on delete restrict,
  constraint commercial_stock_project_org_fk
    foreign key (organization_id,project_id)
    references public.projects(organization_id,id) on delete restrict,
  constraint commercial_stock_movements_request_key unique (organization_id,request_id)
);

create table public.subscription_payment_orders (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  plan_id uuid not null references public.subscription_plans(id) on delete restrict,
  created_by uuid not null references auth.users(id) on delete restrict,
  provider text not null default 'paymob' check (provider='paymob'),
  special_reference text not null unique,
  paymob_intention_id text,
  paymob_order_id text unique,
  provider_transaction_id text unique,
  amount_minor bigint not null check (amount_minor>0),
  currency character(3) not null default 'EGP' check (currency='EGP'),
  status text not null default 'pending' check (status in ('pending','succeeded','failed','expired')),
  expires_at timestamptz not null default (now()+interval '45 minutes'),
  paid_at timestamptz,
  failure_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint subscription_payment_orders_org_id_key unique (organization_id,id)
);

create table public.paymob_duplicate_charge_alerts (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  payment_order_id uuid not null references public.subscription_payment_orders(id) on delete restrict,
  provider_transaction_id text not null unique,
  provider_event_id text not null,
  amount_minor bigint not null check (amount_minor>0),
  currency text not null check (currency='EGP'),
  status text not null default 'requires_review'
    check (status in ('requires_review','refund_requested','refunded','no_refund_required')),
  detected_at timestamptz not null default now(),
  resolved_at timestamptz,
  resolution_note text,
  resolved_by uuid references auth.users(id) on delete set null,
  provider_refund_transaction_id text,
  refund_amount_minor bigint,
  refund_confirmed_at timestamptz,
  constraint paymob_duplicate_alert_resolution_check check (
    (status='requires_review' and resolved_at is null)
    or (status<>'requires_review' and resolved_at is not null and length(coalesce(resolution_note,''))>=5)
  )
);

alter table public.paymob_duplicate_charge_alerts
  add constraint paymob_duplicate_alert_refund_confirmation_check check (
    (status='refunded'
      and provider_refund_transaction_id is not null
      and length(trim(provider_refund_transaction_id)) between 1 and 100
      and refund_amount_minor between 1 and amount_minor
      and refund_confirmed_at is not null)
    or
    (status<>'refunded'
      and provider_refund_transaction_id is null
      and refund_amount_minor is null
      and refund_confirmed_at is null)
  );

-- Supporting uniqueness for all tenant composite FK targets.
alter table public.organization_invitations
  add constraint organization_invitations_org_id_key unique (organization_id,id);
alter table public.unit_sale_refunds
  add constraint unit_sale_refunds_org_id_key unique (organization_id,id);
alter table public.unit_sale_cancellations
  add constraint unit_sale_cancellations_org_id_key unique (organization_id,id);
alter table public.unit_reservation_deposit_application_reversals
  add constraint unit_reservation_deposit_application_reversals_org_id_key unique (organization_id,id);
alter table public.unit_sale_reservation_links
  add constraint unit_sale_reservation_links_org_id_key unique (organization_id,id);
alter table public.paymob_duplicate_charge_alerts
  add constraint paymob_duplicate_charge_alerts_org_id_key unique (organization_id,id);

commit;
