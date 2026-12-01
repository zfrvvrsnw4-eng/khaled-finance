-- Schema-only snapshot of the 28 legacy Khaled Finance public tables from production.

-- Intended only to reconstruct an EMPTY development database before the commercial tenant migration.

-- DO NOT run against production. This file contains no row data, grants, policies, or secrets.

begin;

create sequence public.journal_entries_entry_number_seq as bigint increment by 1 minvalue 1 maxvalue 9223372036854775807 start with 1 cache 1 no cycle;

create table public.accounts (
  id uuid default gen_random_uuid() not null,
  account_name text not null,
  account_type text not null,
  owner_person_id uuid,
  project_id uuid,
  currency text default 'EGP'::text not null,
  opening_balance numeric(18,2) default 0 not null,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  normal_balance text,
  account_category text
);

create table public.agreements (
  id uuid default gen_random_uuid() not null,
  project_id uuid not null,
  person_id uuid not null,
  capital_amount numeric(18,2) not null,
  investor_profit_allocation_pct numeric(7,4),
  investor_loss_allocation_pct numeric(7,4),
  baba_profit_cut_pct numeric(7,4) default 0 not null,
  agreement_date date default CURRENT_DATE not null,
  valid_from date default CURRENT_DATE not null,
  valid_to date,
  notes text,
  created_at timestamp with time zone default now() not null,
  is_terminated boolean default false not null
);

create table public.audit_logs (
  id uuid default gen_random_uuid() not null,
  user_id uuid,
  action text not null,
  table_name text not null,
  record_id uuid,
  old_data jsonb,
  new_data jsonb,
  created_at timestamp with time zone default now() not null
);

create table public.journal_entries (
  id uuid default gen_random_uuid() not null,
  entry_number bigint default nextval('journal_entries_entry_number_seq'::regclass) not null,
  entry_date timestamp with time zone default now() not null,
  description text,
  status text default 'draft'::text not null,
  transaction_id uuid,
  created_at timestamp with time zone default now() not null
);

create table public.journal_lines (
  id uuid default gen_random_uuid() not null,
  journal_entry_id uuid not null,
  account_id uuid not null,
  debit numeric(18,2) default 0 not null,
  credit numeric(18,2) default 0 not null,
  description text
);

create table public.party_loss_ledger (
  id uuid default gen_random_uuid() not null,
  project_id uuid not null,
  party_type text not null,
  person_id uuid,
  settlement_id uuid not null,
  entry_type text not null,
  amount numeric(18,2) not null,
  description text,
  created_at timestamp with time zone default now() not null
);

create table public.party_loss_recovery_links (
  id uuid default gen_random_uuid() not null,
  recovery_entry_id uuid not null,
  original_loss_entry_id uuid not null,
  amount numeric(14,2) not null,
  created_at timestamp with time zone default now() not null
);

create table public.people (
  id uuid default gen_random_uuid() not null,
  full_name text not null,
  phone text,
  notes text,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null
);

create table public.project_closure_payments (
  id uuid default gen_random_uuid() not null,
  closure_id uuid not null,
  account_id uuid not null,
  amount numeric(18,2) not null,
  payment_date timestamp with time zone default now() not null,
  reference_number text,
  notes text,
  request_id uuid not null,
  transaction_id uuid not null,
  journal_entry_id uuid not null,
  status text default 'completed'::text not null,
  reversal_journal_entry_id uuid,
  reversed_at timestamp with time zone,
  reversed_by uuid,
  reversal_reason text,
  created_at timestamp with time zone default now() not null
);

create table public.project_closures (
  id uuid default gen_random_uuid() not null,
  project_id uuid not null,
  final_settlement_id uuid not null,
  closing_date date not null,
  capital_returned numeric(18,2) default 0 not null,
  owner_profit_due numeric(18,2) default 0 not null,
  notes text,
  closed_by uuid not null,
  created_at timestamp with time zone default now() not null
);

create table public.project_cost_entries (
  id uuid default gen_random_uuid() not null,
  project_id uuid not null,
  cost_type text not null,
  amount numeric(18,2) not null,
  cost_date timestamp with time zone default now() not null,
  description text not null,
  account_id uuid not null,
  transaction_id uuid not null,
  request_id uuid not null,
  created_at timestamp with time zone default now() not null
);

create table public.project_settlements (
  id uuid default gen_random_uuid() not null,
  project_id uuid not null,
  period_start date not null,
  period_end date not null,
  status text default 'draft'::text not null,
  total_project_profit numeric(18,2) default 0 not null,
  total_project_loss numeric(18,2) default 0 not null,
  notes text,
  created_at timestamp with time zone default now() not null,
  approved_at timestamp with time zone,
  approved_by uuid
);

create table public.project_units (
  id uuid default gen_random_uuid() not null,
  project_id uuid not null,
  unit_code text not null,
  floor_label text,
  area_m2 numeric(12,2),
  bedrooms integer,
  unit_type text default 'apartment'::text not null,
  status text default 'available'::text not null,
  notes text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null
);

create table public.projects (
  id uuid default gen_random_uuid() not null,
  project_name text not null,
  description text,
  status text default 'active'::text not null,
  profit_distribution_method text default 'capital'::text not null,
  loss_distribution_method text default 'agreement'::text not null,
  baba_loss_share_pct numeric(7,4) default 0 not null,
  start_date date,
  created_at timestamp with time zone default now() not null
);

create table public.settlement_agreement_snapshots (
  id uuid default gen_random_uuid() not null,
  settlement_id uuid not null,
  person_id uuid not null,
  original_agreement_id uuid not null,
  capital_amount numeric(18,2) not null,
  investor_profit_allocation_pct numeric(7,4) not null,
  investor_loss_allocation_pct numeric(7,4) not null,
  baba_profit_cut_pct numeric(7,4) not null,
  captured_at timestamp with time zone default now() not null
);

create table public.settlement_allocations (
  id uuid default gen_random_uuid() not null,
  settlement_id uuid not null,
  party_type text not null,
  person_id uuid,
  profit_base_share numeric(18,2) default 0 not null,
  baba_profit_cut numeric(18,2) default 0 not null,
  net_profit_entitlement numeric(18,2) default 0 not null,
  opening_loss_balance numeric(18,2) default 0 not null,
  current_loss_share numeric(18,2) default 0 not null,
  loss_recovered_from_profit numeric(18,2) default 0 not null,
  closing_loss_balance numeric(18,2) default 0 not null,
  net_payable numeric(18,2) default 0 not null,
  created_at timestamp with time zone default now() not null
);

create table public.settlement_payments (
  id uuid default gen_random_uuid() not null,
  allocation_id uuid not null,
  account_id uuid not null,
  payment_type text not null,
  amount numeric(18,2) not null,
  payment_date timestamp with time zone default now() not null,
  reference_number text,
  notes text,
  created_at timestamp with time zone default now() not null,
  transaction_id uuid not null,
  journal_entry_id uuid not null,
  request_id uuid not null,
  status text default 'completed'::text not null,
  reversal_journal_entry_id uuid,
  reversed_at timestamp with time zone,
  reversed_by uuid,
  reversal_reason text
);

create table public.transaction_audit_log (
  id uuid default gen_random_uuid() not null,
  transaction_id uuid not null,
  action text not null,
  old_data jsonb,
  new_data jsonb,
  reason text not null,
  performed_by uuid not null,
  performed_at timestamp with time zone default now() not null
);

create table public.transactions (
  id uuid default gen_random_uuid() not null,
  transaction_type text not null,
  amount numeric(18,2) not null,
  transaction_date timestamp with time zone default now() not null,
  description text,
  project_id uuid,
  person_id uuid,
  from_account_id uuid,
  to_account_id uuid,
  created_at timestamp with time zone default now() not null,
  request_id uuid,
  status text default 'active'::text not null,
  reversal_journal_entry_id uuid,
  replaced_by_transaction_id uuid
);

create table public.unit_installment_allocations (
  id uuid default gen_random_uuid() not null,
  installment_id uuid not null,
  receipt_id uuid not null,
  amount numeric(18,2) not null,
  created_at timestamp with time zone default now() not null
);

create table public.unit_installments (
  id uuid default gen_random_uuid() not null,
  sale_id uuid not null,
  installment_no integer not null,
  due_date date not null,
  amount numeric(18,2) not null,
  description text,
  created_at timestamp with time zone default now() not null
);

create table public.unit_reservation_deposit_applications (
  id uuid default gen_random_uuid() not null,
  deposit_id uuid not null,
  sale_id uuid not null,
  amount numeric(18,2) not null,
  receipt_id uuid not null,
  transaction_id uuid not null,
  created_at timestamp with time zone default now() not null
);

create table public.unit_reservation_deposit_refunds (
  id uuid default gen_random_uuid() not null,
  deposit_id uuid not null,
  account_id uuid not null,
  amount numeric(18,2) not null,
  refund_date timestamp with time zone default now() not null,
  notes text,
  request_id uuid not null,
  transaction_id uuid not null,
  created_by uuid default auth.uid() not null,
  created_at timestamp with time zone default now() not null
);

create table public.unit_reservation_deposits (
  id uuid default gen_random_uuid() not null,
  reservation_id uuid not null,
  account_id uuid not null,
  liability_account_id uuid not null,
  amount numeric(18,2) not null,
  receipt_date timestamp with time zone default now() not null,
  notes text,
  request_id uuid not null,
  transaction_id uuid not null,
  created_by uuid default auth.uid() not null,
  created_at timestamp with time zone default now() not null
);

create table public.unit_reservations (
  id uuid default gen_random_uuid() not null,
  unit_id uuid not null,
  customer_name text not null,
  customer_phone text,
  reservation_date date default CURRENT_DATE not null,
  deposit_agreed numeric(18,2) default 0 not null,
  notes text,
  status text default 'active'::text not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null
);

create table public.unit_sale_receipts (
  id uuid default gen_random_uuid() not null,
  sale_id uuid not null,
  account_id uuid not null,
  amount numeric(18,2) not null,
  receipt_date timestamp with time zone default now() not null,
  reference_number text,
  notes text,
  request_id uuid not null,
  transaction_id uuid not null,
  status text default 'completed'::text not null,
  created_at timestamp with time zone default now() not null
);

create table public.unit_sales (
  id uuid default gen_random_uuid() not null,
  unit_id uuid not null,
  buyer_name text not null,
  buyer_phone text,
  contract_date date default CURRENT_DATE not null,
  sale_price numeric(18,2) not null,
  status text default 'active'::text not null,
  notes text,
  created_at timestamp with time zone default now() not null
);

create table public.user_profiles (
  user_id uuid not null,
  full_name text not null,
  role text not null,
  created_at timestamp with time zone default now() not null
);

alter table public.accounts add constraint accounts_account_type_check CHECK (account_type = ANY (ARRAY['cash'::text, 'bank'::text, 'investor_funds'::text, 'project_funds'::text, 'personal'::text, 'asset'::text, 'liability'::text, 'equity'::text, 'revenue'::text, 'expense'::text]));

alter table public.accounts add constraint accounts_investor_funds_owner_required CHECK (account_type <> 'investor_funds'::text OR owner_person_id IS NOT NULL);

alter table public.accounts add constraint accounts_normal_balance_check CHECK (normal_balance = ANY (ARRAY['debit'::text, 'credit'::text]));

alter table public.accounts add constraint accounts_opening_balance_must_be_zero CHECK (opening_balance = 0::numeric);

alter table public.accounts add constraint accounts_owner_person_id_fkey FOREIGN KEY (owner_person_id) REFERENCES people(id);

alter table public.accounts add constraint accounts_pkey PRIMARY KEY (id);

alter table public.accounts add constraint accounts_project_funds_project_required CHECK (account_type <> 'project_funds'::text OR project_id IS NOT NULL);

alter table public.accounts add constraint accounts_project_id_fkey FOREIGN KEY (project_id) REFERENCES projects(id);

alter table public.accounts add constraint accounts_revenue_expense_project_required CHECK ((account_type <> ALL (ARRAY['revenue'::text, 'expense'::text])) OR project_id IS NOT NULL);

alter table public.agreements add constraint agreements_baba_profit_cut_pct_check CHECK (baba_profit_cut_pct >= 0::numeric AND baba_profit_cut_pct <= 100::numeric);

alter table public.agreements add constraint agreements_capital_amount_check CHECK (capital_amount > 0::numeric);

alter table public.agreements add constraint agreements_check CHECK (valid_to IS NULL OR valid_to >= valid_from);

alter table public.agreements add constraint agreements_investor_loss_allocation_pct_check CHECK (investor_loss_allocation_pct >= 0::numeric AND investor_loss_allocation_pct <= 100::numeric);

alter table public.agreements add constraint agreements_investor_profit_allocation_pct_check CHECK (investor_profit_allocation_pct >= 0::numeric AND investor_profit_allocation_pct <= 100::numeric);

alter table public.agreements add constraint agreements_person_id_fkey FOREIGN KEY (person_id) REFERENCES people(id);

alter table public.agreements add constraint agreements_pkey PRIMARY KEY (id);

alter table public.agreements add constraint agreements_project_id_fkey FOREIGN KEY (project_id) REFERENCES projects(id);

alter table public.audit_logs add constraint audit_logs_pkey PRIMARY KEY (id);

alter table public.audit_logs add constraint audit_logs_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id);

alter table public.journal_entries add constraint journal_entries_entry_number_key UNIQUE (entry_number);

alter table public.journal_entries add constraint journal_entries_pkey PRIMARY KEY (id);

alter table public.journal_entries add constraint journal_entries_status_check CHECK (status = ANY (ARRAY['draft'::text, 'posted'::text, 'reversed'::text]));

alter table public.journal_entries add constraint journal_entries_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES transactions(id);

alter table public.journal_lines add constraint journal_lines_account_id_fkey FOREIGN KEY (account_id) REFERENCES accounts(id);

alter table public.journal_lines add constraint journal_lines_check CHECK (debit > 0::numeric AND credit = 0::numeric OR credit > 0::numeric AND debit = 0::numeric);

alter table public.journal_lines add constraint journal_lines_credit_check CHECK (credit >= 0::numeric);

alter table public.journal_lines add constraint journal_lines_debit_check CHECK (debit >= 0::numeric);

alter table public.journal_lines add constraint journal_lines_journal_entry_id_fkey FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id);

alter table public.journal_lines add constraint journal_lines_pkey PRIMARY KEY (id);

alter table public.party_loss_ledger add constraint party_loss_ledger_amount_check CHECK (amount > 0::numeric);

alter table public.party_loss_ledger add constraint party_loss_ledger_check CHECK (party_type = 'owner'::text AND person_id IS NULL OR party_type = 'investor'::text AND person_id IS NOT NULL);

alter table public.party_loss_ledger add constraint party_loss_ledger_entry_type_check CHECK (entry_type = ANY (ARRAY['loss_created'::text, 'loss_recovered'::text]));

alter table public.party_loss_ledger add constraint party_loss_ledger_party_type_check CHECK (party_type = ANY (ARRAY['owner'::text, 'investor'::text]));

alter table public.party_loss_ledger add constraint party_loss_ledger_person_id_fkey FOREIGN KEY (person_id) REFERENCES people(id);

alter table public.party_loss_ledger add constraint party_loss_ledger_pkey PRIMARY KEY (id);

alter table public.party_loss_ledger add constraint party_loss_ledger_project_id_fkey FOREIGN KEY (project_id) REFERENCES projects(id);

alter table public.party_loss_ledger add constraint party_loss_ledger_settlement_id_fkey FOREIGN KEY (settlement_id) REFERENCES project_settlements(id);

alter table public.party_loss_recovery_links add constraint chk_different_loss_entries CHECK (recovery_entry_id <> original_loss_entry_id);

alter table public.party_loss_recovery_links add constraint party_loss_recovery_links_amount_check CHECK (amount > 0::numeric);

alter table public.party_loss_recovery_links add constraint party_loss_recovery_links_original_loss_entry_id_fkey FOREIGN KEY (original_loss_entry_id) REFERENCES party_loss_ledger(id);

alter table public.party_loss_recovery_links add constraint party_loss_recovery_links_pkey PRIMARY KEY (id);

alter table public.party_loss_recovery_links add constraint party_loss_recovery_links_recovery_entry_id_fkey FOREIGN KEY (recovery_entry_id) REFERENCES party_loss_ledger(id);

alter table public.party_loss_recovery_links add constraint uq_recovery_original_loss UNIQUE (recovery_entry_id, original_loss_entry_id);

alter table public.people add constraint people_pkey PRIMARY KEY (id);

alter table public.project_closure_payments add constraint project_closure_payments_account_id_fkey FOREIGN KEY (account_id) REFERENCES accounts(id);

alter table public.project_closure_payments add constraint project_closure_payments_amount_check CHECK (amount > 0::numeric);

alter table public.project_closure_payments add constraint project_closure_payments_closure_id_fkey FOREIGN KEY (closure_id) REFERENCES project_closures(id);

alter table public.project_closure_payments add constraint project_closure_payments_journal_entry_id_fkey FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id);

alter table public.project_closure_payments add constraint project_closure_payments_pkey PRIMARY KEY (id);

alter table public.project_closure_payments add constraint project_closure_payments_request_id_key UNIQUE (request_id);

alter table public.project_closure_payments add constraint project_closure_payments_reversal_journal_entry_id_fkey FOREIGN KEY (reversal_journal_entry_id) REFERENCES journal_entries(id);

alter table public.project_closure_payments add constraint project_closure_payments_reversed_by_fkey FOREIGN KEY (reversed_by) REFERENCES auth.users(id);

alter table public.project_closure_payments add constraint project_closure_payments_status_check CHECK (status = ANY (ARRAY['completed'::text, 'reversed'::text]));

alter table public.project_closure_payments add constraint project_closure_payments_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES transactions(id);

alter table public.project_closures add constraint project_closures_capital_returned_check CHECK (capital_returned >= 0::numeric);

alter table public.project_closures add constraint project_closures_closed_by_fkey FOREIGN KEY (closed_by) REFERENCES auth.users(id);

alter table public.project_closures add constraint project_closures_final_settlement_id_fkey FOREIGN KEY (final_settlement_id) REFERENCES project_settlements(id);

alter table public.project_closures add constraint project_closures_owner_profit_due_check CHECK (owner_profit_due >= 0::numeric);

alter table public.project_closures add constraint project_closures_pkey PRIMARY KEY (id);

alter table public.project_closures add constraint project_closures_project_id_fkey FOREIGN KEY (project_id) REFERENCES projects(id);

alter table public.project_closures add constraint project_closures_project_id_key UNIQUE (project_id);

alter table public.project_cost_entries add constraint project_cost_entries_account_id_fkey FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT;

alter table public.project_cost_entries add constraint project_cost_entries_amount_check CHECK (amount > 0::numeric);

alter table public.project_cost_entries add constraint project_cost_entries_cost_type_check CHECK (cost_type = ANY (ARRAY['land'::text, 'construction'::text, 'engineering'::text, 'permits'::text, 'utilities'::text, 'marketing'::text, 'other'::text]));

alter table public.project_cost_entries add constraint project_cost_entries_pkey PRIMARY KEY (id);

alter table public.project_cost_entries add constraint project_cost_entries_project_id_fkey FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE RESTRICT;

alter table public.project_cost_entries add constraint project_cost_entries_request_id_key UNIQUE (request_id);

alter table public.project_cost_entries add constraint project_cost_entries_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT;

alter table public.project_cost_entries add constraint project_cost_entries_transaction_id_key UNIQUE (transaction_id);

alter table public.project_settlements add constraint project_settlements_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES auth.users(id);

alter table public.project_settlements add constraint project_settlements_check CHECK (period_end >= period_start);

alter table public.project_settlements add constraint project_settlements_pkey PRIMARY KEY (id);

alter table public.project_settlements add constraint project_settlements_project_id_fkey FOREIGN KEY (project_id) REFERENCES projects(id);

alter table public.project_settlements add constraint project_settlements_project_id_period_start_period_end_key UNIQUE (project_id, period_start, period_end);

alter table public.project_settlements add constraint project_settlements_status_check CHECK (status = ANY (ARRAY['draft'::text, 'approved'::text, 'reversed'::text]));

alter table public.project_units add constraint project_units_area_m2_check CHECK (area_m2 IS NULL OR area_m2 > 0::numeric);

alter table public.project_units add constraint project_units_bedrooms_check CHECK (bedrooms IS NULL OR bedrooms >= 0);

alter table public.project_units add constraint project_units_pkey PRIMARY KEY (id);

alter table public.project_units add constraint project_units_project_id_fkey FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE RESTRICT;

alter table public.project_units add constraint project_units_project_id_unit_code_key UNIQUE (project_id, unit_code);

alter table public.project_units add constraint project_units_status_check CHECK (status = ANY (ARRAY['available'::text, 'reserved'::text, 'sold'::text, 'delivered'::text]));

alter table public.projects add constraint projects_baba_loss_share_pct_check CHECK (baba_loss_share_pct >= 0::numeric AND baba_loss_share_pct <= 100::numeric);

alter table public.projects add constraint projects_loss_distribution_method_check CHECK (loss_distribution_method = ANY (ARRAY['capital'::text, 'agreement'::text]));

alter table public.projects add constraint projects_pkey PRIMARY KEY (id);

alter table public.projects add constraint projects_profit_distribution_method_check CHECK (profit_distribution_method = ANY (ARRAY['capital'::text, 'agreement'::text]));

alter table public.projects add constraint projects_status_check CHECK (status = ANY (ARRAY['active'::text, 'completed'::text, 'suspended'::text]));

alter table public.settlement_agreement_snapshots add constraint settlement_agreement_snapsho_investor_loss_allocation_pct_check CHECK (investor_loss_allocation_pct >= 0::numeric AND investor_loss_allocation_pct <= 100::numeric);

alter table public.settlement_agreement_snapshots add constraint settlement_agreement_snapsho_investor_profit_allocation_p_check CHECK (investor_profit_allocation_pct >= 0::numeric AND investor_profit_allocation_pct <= 100::numeric);

alter table public.settlement_agreement_snapshots add constraint settlement_agreement_snapshots_baba_profit_cut_pct_check CHECK (baba_profit_cut_pct >= 0::numeric AND baba_profit_cut_pct <= 100::numeric);

alter table public.settlement_agreement_snapshots add constraint settlement_agreement_snapshots_capital_amount_check CHECK (capital_amount >= 0::numeric);

alter table public.settlement_agreement_snapshots add constraint settlement_agreement_snapshots_original_agreement_id_fkey FOREIGN KEY (original_agreement_id) REFERENCES agreements(id);

alter table public.settlement_agreement_snapshots add constraint settlement_agreement_snapshots_person_id_fkey FOREIGN KEY (person_id) REFERENCES people(id);

alter table public.settlement_agreement_snapshots add constraint settlement_agreement_snapshots_pkey PRIMARY KEY (id);

alter table public.settlement_agreement_snapshots add constraint settlement_agreement_snapshots_settlement_id_fkey FOREIGN KEY (settlement_id) REFERENCES project_settlements(id);

alter table public.settlement_agreement_snapshots add constraint settlement_agreement_snapshots_settlement_id_person_id_key UNIQUE (settlement_id, person_id);

alter table public.settlement_allocations add constraint settlement_allocations_baba_profit_cut_check CHECK (baba_profit_cut >= 0::numeric);

alter table public.settlement_allocations add constraint settlement_allocations_check CHECK (party_type = 'owner'::text AND person_id IS NULL OR party_type = 'investor'::text AND person_id IS NOT NULL);

alter table public.settlement_allocations add constraint settlement_allocations_check1 CHECK (loss_recovered_from_profit <= (opening_loss_balance + current_loss_share));

alter table public.settlement_allocations add constraint settlement_allocations_closing_loss_balance_check CHECK (closing_loss_balance >= 0::numeric);

alter table public.settlement_allocations add constraint settlement_allocations_current_loss_share_check CHECK (current_loss_share >= 0::numeric);

alter table public.settlement_allocations add constraint settlement_allocations_loss_recovered_from_profit_check CHECK (loss_recovered_from_profit >= 0::numeric);

alter table public.settlement_allocations add constraint settlement_allocations_net_payable_check CHECK (net_payable >= 0::numeric);

alter table public.settlement_allocations add constraint settlement_allocations_net_profit_entitlement_check CHECK (net_profit_entitlement >= 0::numeric);

alter table public.settlement_allocations add constraint settlement_allocations_opening_loss_balance_check CHECK (opening_loss_balance >= 0::numeric);

alter table public.settlement_allocations add constraint settlement_allocations_party_type_check CHECK (party_type = ANY (ARRAY['owner'::text, 'investor'::text]));

alter table public.settlement_allocations add constraint settlement_allocations_person_id_fkey FOREIGN KEY (person_id) REFERENCES people(id);

alter table public.settlement_allocations add constraint settlement_allocations_pkey PRIMARY KEY (id);

alter table public.settlement_allocations add constraint settlement_allocations_profit_base_share_check CHECK (profit_base_share >= 0::numeric);

alter table public.settlement_allocations add constraint settlement_allocations_settlement_id_fkey FOREIGN KEY (settlement_id) REFERENCES project_settlements(id);

alter table public.settlement_allocations add constraint settlement_allocations_settlement_id_person_id_key UNIQUE (settlement_id, person_id);

alter table public.settlement_payments add constraint settlement_payments_account_id_fkey FOREIGN KEY (account_id) REFERENCES accounts(id);

alter table public.settlement_payments add constraint settlement_payments_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES settlement_allocations(id);

alter table public.settlement_payments add constraint settlement_payments_amount_check CHECK (amount > 0::numeric);

alter table public.settlement_payments add constraint settlement_payments_journal_entry_id_fkey FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id);

alter table public.settlement_payments add constraint settlement_payments_payment_type_check CHECK (payment_type = ANY (ARRAY['profit_payout'::text, 'capital_return'::text, 'loss_contribution'::text, 'other'::text]));

alter table public.settlement_payments add constraint settlement_payments_pkey PRIMARY KEY (id);

alter table public.settlement_payments add constraint settlement_payments_reversal_entry_fkey FOREIGN KEY (reversal_journal_entry_id) REFERENCES journal_entries(id);

alter table public.settlement_payments add constraint settlement_payments_reversed_by_fkey FOREIGN KEY (reversed_by) REFERENCES auth.users(id);

alter table public.settlement_payments add constraint settlement_payments_status_check CHECK (status = ANY (ARRAY['completed'::text, 'reversed'::text]));

alter table public.settlement_payments add constraint settlement_payments_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES transactions(id);

alter table public.transaction_audit_log add constraint transaction_audit_log_action_check CHECK (action = ANY (ARRAY['edited'::text, 'cancelled'::text, 'settlement_payment_created'::text, 'owner_closure_profit_paid'::text]));

alter table public.transaction_audit_log add constraint transaction_audit_log_performed_by_fkey FOREIGN KEY (performed_by) REFERENCES auth.users(id);

alter table public.transaction_audit_log add constraint transaction_audit_log_pkey PRIMARY KEY (id);

alter table public.transactions add constraint transactions_amount_check CHECK (amount > 0::numeric);

alter table public.transactions add constraint transactions_from_account_id_fkey FOREIGN KEY (from_account_id) REFERENCES accounts(id);

alter table public.transactions add constraint transactions_person_id_fkey FOREIGN KEY (person_id) REFERENCES people(id);

alter table public.transactions add constraint transactions_pkey PRIMARY KEY (id);

alter table public.transactions add constraint transactions_project_id_fkey FOREIGN KEY (project_id) REFERENCES projects(id);

alter table public.transactions add constraint transactions_replaced_by_fkey FOREIGN KEY (replaced_by_transaction_id) REFERENCES transactions(id);

alter table public.transactions add constraint transactions_reversal_entry_fkey FOREIGN KEY (reversal_journal_entry_id) REFERENCES journal_entries(id);

alter table public.transactions add constraint transactions_status_check CHECK (status = ANY (ARRAY['active'::text, 'superseded'::text, 'cancelled'::text]));

alter table public.transactions add constraint transactions_to_account_id_fkey FOREIGN KEY (to_account_id) REFERENCES accounts(id);

alter table public.transactions add constraint transactions_transaction_type_check CHECK (transaction_type = ANY (ARRAY['income'::text, 'expense'::text, 'transfer'::text, 'investment'::text, 'withdrawal'::text, 'profit'::text, 'loss'::text]));

alter table public.unit_installment_allocations add constraint unit_installment_allocations_amount_check CHECK (amount > 0::numeric);

alter table public.unit_installment_allocations add constraint unit_installment_allocations_installment_id_fkey FOREIGN KEY (installment_id) REFERENCES unit_installments(id) ON DELETE RESTRICT;

alter table public.unit_installment_allocations add constraint unit_installment_allocations_installment_id_receipt_id_key UNIQUE (installment_id, receipt_id);

alter table public.unit_installment_allocations add constraint unit_installment_allocations_pkey PRIMARY KEY (id);

alter table public.unit_installment_allocations add constraint unit_installment_allocations_receipt_id_fkey FOREIGN KEY (receipt_id) REFERENCES unit_sale_receipts(id) ON DELETE RESTRICT;

alter table public.unit_installments add constraint unit_installments_amount_check CHECK (amount > 0::numeric);

alter table public.unit_installments add constraint unit_installments_installment_no_check CHECK (installment_no > 0);

alter table public.unit_installments add constraint unit_installments_pkey PRIMARY KEY (id);

alter table public.unit_installments add constraint unit_installments_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES unit_sales(id) ON DELETE RESTRICT;

alter table public.unit_installments add constraint unit_installments_sale_id_installment_no_key UNIQUE (sale_id, installment_no);

alter table public.unit_reservation_deposit_applications add constraint unit_reservation_deposit_applications_amount_check CHECK (amount > 0::numeric);

alter table public.unit_reservation_deposit_applications add constraint unit_reservation_deposit_applications_deposit_id_fkey FOREIGN KEY (deposit_id) REFERENCES unit_reservation_deposits(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposit_applications add constraint unit_reservation_deposit_applications_deposit_id_key UNIQUE (deposit_id);

alter table public.unit_reservation_deposit_applications add constraint unit_reservation_deposit_applications_pkey PRIMARY KEY (id);

alter table public.unit_reservation_deposit_applications add constraint unit_reservation_deposit_applications_receipt_id_fkey FOREIGN KEY (receipt_id) REFERENCES unit_sale_receipts(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposit_applications add constraint unit_reservation_deposit_applications_receipt_id_key UNIQUE (receipt_id);

alter table public.unit_reservation_deposit_applications add constraint unit_reservation_deposit_applications_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES unit_sales(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposit_applications add constraint unit_reservation_deposit_applications_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposit_applications add constraint unit_reservation_deposit_applications_transaction_id_key UNIQUE (transaction_id);

alter table public.unit_reservation_deposit_refunds add constraint unit_reservation_deposit_refunds_account_id_fkey FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposit_refunds add constraint unit_reservation_deposit_refunds_amount_check CHECK (amount > 0::numeric);

alter table public.unit_reservation_deposit_refunds add constraint unit_reservation_deposit_refunds_deposit_id_fkey FOREIGN KEY (deposit_id) REFERENCES unit_reservation_deposits(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposit_refunds add constraint unit_reservation_deposit_refunds_pkey PRIMARY KEY (id);

alter table public.unit_reservation_deposit_refunds add constraint unit_reservation_deposit_refunds_request_id_key UNIQUE (request_id);

alter table public.unit_reservation_deposit_refunds add constraint unit_reservation_deposit_refunds_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposit_refunds add constraint unit_reservation_deposit_refunds_transaction_id_key UNIQUE (transaction_id);

alter table public.unit_reservation_deposits add constraint unit_reservation_deposits_account_id_fkey FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposits add constraint unit_reservation_deposits_amount_check CHECK (amount > 0::numeric);

alter table public.unit_reservation_deposits add constraint unit_reservation_deposits_liability_account_id_fkey FOREIGN KEY (liability_account_id) REFERENCES accounts(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposits add constraint unit_reservation_deposits_pkey PRIMARY KEY (id);

alter table public.unit_reservation_deposits add constraint unit_reservation_deposits_request_id_key UNIQUE (request_id);

alter table public.unit_reservation_deposits add constraint unit_reservation_deposits_reservation_id_fkey FOREIGN KEY (reservation_id) REFERENCES unit_reservations(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposits add constraint unit_reservation_deposits_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT;

alter table public.unit_reservation_deposits add constraint unit_reservation_deposits_transaction_id_key UNIQUE (transaction_id);

alter table public.unit_reservations add constraint unit_reservations_customer_name_check CHECK (length(btrim(customer_name)) > 0);

alter table public.unit_reservations add constraint unit_reservations_deposit_agreed_check CHECK (deposit_agreed >= 0::numeric);

alter table public.unit_reservations add constraint unit_reservations_pkey PRIMARY KEY (id);

alter table public.unit_reservations add constraint unit_reservations_status_check CHECK (status = ANY (ARRAY['active'::text, 'cancelled'::text, 'converted'::text]));

alter table public.unit_reservations add constraint unit_reservations_unit_id_fkey FOREIGN KEY (unit_id) REFERENCES project_units(id) ON DELETE RESTRICT;

alter table public.unit_sale_receipts add constraint unit_sale_receipts_account_id_fkey FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT;

alter table public.unit_sale_receipts add constraint unit_sale_receipts_amount_check CHECK (amount > 0::numeric);

alter table public.unit_sale_receipts add constraint unit_sale_receipts_pkey PRIMARY KEY (id);

alter table public.unit_sale_receipts add constraint unit_sale_receipts_request_id_key UNIQUE (request_id);

alter table public.unit_sale_receipts add constraint unit_sale_receipts_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES unit_sales(id) ON DELETE RESTRICT;

alter table public.unit_sale_receipts add constraint unit_sale_receipts_status_check CHECK (status = ANY (ARRAY['completed'::text, 'reversed'::text]));

alter table public.unit_sale_receipts add constraint unit_sale_receipts_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE RESTRICT;

alter table public.unit_sale_receipts add constraint unit_sale_receipts_transaction_id_key UNIQUE (transaction_id);

alter table public.unit_sales add constraint unit_sales_pkey PRIMARY KEY (id);

alter table public.unit_sales add constraint unit_sales_sale_price_check CHECK (sale_price > 0::numeric);

alter table public.unit_sales add constraint unit_sales_status_check CHECK (status = ANY (ARRAY['active'::text, 'cancelled'::text]));

alter table public.unit_sales add constraint unit_sales_unit_id_fkey FOREIGN KEY (unit_id) REFERENCES project_units(id) ON DELETE RESTRICT;

alter table public.unit_sales add constraint unit_sales_unit_id_key UNIQUE (unit_id);

alter table public.user_profiles add constraint user_profiles_pkey PRIMARY KEY (user_id);

alter table public.user_profiles add constraint user_profiles_role_check CHECK (role = ANY (ARRAY['owner'::text, 'operator'::text]));

alter table public.user_profiles add constraint user_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

CREATE INDEX idx_accounts_owner_person_id ON public.accounts USING btree (owner_person_id);

CREATE INDEX idx_accounts_project_id ON public.accounts USING btree (project_id);

CREATE UNIQUE INDEX agreements_unique_start ON public.agreements USING btree (project_id, person_id, valid_from);

CREATE INDEX idx_agreements_person_id ON public.agreements USING btree (person_id);

CREATE INDEX idx_audit_logs_user_id ON public.audit_logs USING btree (user_id);

CREATE UNIQUE INDEX uq_journal_entries_transaction_id ON public.journal_entries USING btree (transaction_id) WHERE (transaction_id IS NOT NULL);

CREATE INDEX idx_journal_lines_account_id ON public.journal_lines USING btree (account_id);

CREATE INDEX idx_journal_lines_journal_entry_id ON public.journal_lines USING btree (journal_entry_id);

CREATE INDEX idx_party_loss_project ON public.party_loss_ledger USING btree (project_id);

CREATE INDEX idx_party_loss_person ON public.party_loss_ledger USING btree (person_id);

CREATE INDEX idx_party_loss_settlement ON public.party_loss_ledger USING btree (settlement_id);

CREATE UNIQUE INDEX uq_party_loss_one_entry_per_settlement ON public.party_loss_ledger USING btree (settlement_id, project_id, party_type, COALESCE(person_id, '00000000-0000-0000-0000-000000000000'::uuid), entry_type);

CREATE INDEX idx_party_loss_recovery_links_original_loss_entry_id ON public.party_loss_recovery_links USING btree (original_loss_entry_id);

CREATE INDEX idx_project_closure_payments_closure_id ON public.project_closure_payments USING btree (closure_id);

CREATE INDEX idx_project_closure_payments_account_id ON public.project_closure_payments USING btree (account_id);

CREATE INDEX idx_project_closure_payments_journal_entry_id ON public.project_closure_payments USING btree (journal_entry_id);

CREATE INDEX idx_project_closure_payments_reversal_journal_entry_id ON public.project_closure_payments USING btree (reversal_journal_entry_id);

CREATE INDEX idx_project_closure_payments_reversed_by ON public.project_closure_payments USING btree (reversed_by);

CREATE INDEX idx_project_closure_payments_transaction_id ON public.project_closure_payments USING btree (transaction_id);

CREATE INDEX idx_project_closures_closed_by ON public.project_closures USING btree (closed_by);

CREATE INDEX idx_project_closures_final_settlement_id ON public.project_closures USING btree (final_settlement_id);

CREATE INDEX project_cost_entries_project_idx ON public.project_cost_entries USING btree (project_id);

CREATE INDEX project_cost_entries_account_id_idx ON public.project_cost_entries USING btree (account_id);

CREATE INDEX idx_project_settlements_approved_by ON public.project_settlements USING btree (approved_by);

CREATE INDEX project_units_project_id_idx ON public.project_units USING btree (project_id);

CREATE INDEX idx_agreement_snapshots_settlement ON public.settlement_agreement_snapshots USING btree (settlement_id);

CREATE INDEX idx_settlement_agreement_snapshots_original_agreement_id ON public.settlement_agreement_snapshots USING btree (original_agreement_id);

CREATE INDEX idx_settlement_agreement_snapshots_person_id ON public.settlement_agreement_snapshots USING btree (person_id);

CREATE UNIQUE INDEX one_owner_allocation_per_settlement ON public.settlement_allocations USING btree (settlement_id) WHERE (party_type = 'owner'::text);

CREATE INDEX idx_settlement_allocations_person_id ON public.settlement_allocations USING btree (person_id);

CREATE INDEX idx_settlement_payments_account_id ON public.settlement_payments USING btree (account_id);

CREATE INDEX idx_settlement_payments_allocation_id ON public.settlement_payments USING btree (allocation_id);

CREATE UNIQUE INDEX settlement_payments_transaction_id_uidx ON public.settlement_payments USING btree (transaction_id) WHERE (transaction_id IS NOT NULL);

CREATE UNIQUE INDEX settlement_payments_journal_entry_id_uidx ON public.settlement_payments USING btree (journal_entry_id) WHERE (journal_entry_id IS NOT NULL);

CREATE UNIQUE INDEX settlement_payments_request_id_uidx ON public.settlement_payments USING btree (request_id) WHERE (request_id IS NOT NULL);

CREATE INDEX idx_settlement_payments_allocation_payment_type ON public.settlement_payments USING btree (allocation_id, payment_type);

CREATE INDEX idx_settlement_payments_reversal_entry_id ON public.settlement_payments USING btree (reversal_journal_entry_id);

CREATE INDEX idx_settlement_payments_reversed_by ON public.settlement_payments USING btree (reversed_by);

CREATE INDEX idx_transaction_audit_log_transaction_id ON public.transaction_audit_log USING btree (transaction_id);

CREATE INDEX idx_transaction_audit_log_performed_by ON public.transaction_audit_log USING btree (performed_by);

CREATE UNIQUE INDEX transactions_request_id_unique ON public.transactions USING btree (request_id) WHERE (request_id IS NOT NULL);

CREATE UNIQUE INDEX idx_transactions_reversal_entry ON public.transactions USING btree (reversal_journal_entry_id) WHERE (reversal_journal_entry_id IS NOT NULL);

CREATE UNIQUE INDEX idx_transactions_replaced_by ON public.transactions USING btree (replaced_by_transaction_id) WHERE (replaced_by_transaction_id IS NOT NULL);

CREATE INDEX idx_transactions_from_account_id ON public.transactions USING btree (from_account_id);

CREATE INDEX idx_transactions_person_id ON public.transactions USING btree (person_id);

CREATE INDEX idx_transactions_project_id ON public.transactions USING btree (project_id);

CREATE INDEX idx_transactions_to_account_id ON public.transactions USING btree (to_account_id);

CREATE INDEX idx_unit_installment_allocations_receipt ON public.unit_installment_allocations USING btree (receipt_id);

CREATE INDEX idx_unit_installments_sale_due ON public.unit_installments USING btree (sale_id, due_date);

CREATE INDEX unit_reservation_deposit_applications_sale_id_idx ON public.unit_reservation_deposit_applications USING btree (sale_id);

CREATE INDEX unit_reservation_deposit_refunds_deposit_idx ON public.unit_reservation_deposit_refunds USING btree (deposit_id, refund_date);

CREATE INDEX unit_reservation_deposit_refunds_account_id_idx ON public.unit_reservation_deposit_refunds USING btree (account_id);

CREATE INDEX unit_reservation_deposits_reservation_idx ON public.unit_reservation_deposits USING btree (reservation_id, receipt_date);

CREATE INDEX unit_reservation_deposits_account_id_idx ON public.unit_reservation_deposits USING btree (account_id);

CREATE INDEX unit_reservation_deposits_liability_account_id_idx ON public.unit_reservation_deposits USING btree (liability_account_id);

CREATE UNIQUE INDEX unit_reservations_one_active_per_unit ON public.unit_reservations USING btree (unit_id) WHERE (status = 'active'::text);

CREATE INDEX unit_sale_receipts_sale_id_idx ON public.unit_sale_receipts USING btree (sale_id);

CREATE INDEX unit_sale_receipts_account_id_idx ON public.unit_sale_receipts USING btree (account_id);

CREATE INDEX unit_sales_unit_id_idx ON public.unit_sales USING btree (unit_id);

alter sequence public.journal_entries_entry_number_seq owned by public.journal_entries.entry_number;

commit;