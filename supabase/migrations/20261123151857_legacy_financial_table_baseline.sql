-- Schema-only baseline extracted from production metadata; no production row data.
create sequence if not exists public.journal_entries_entry_number_seq;

create table public.accounts (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  account_name text NOT NULL,
  account_type text NOT NULL,
  owner_person_id uuid,
  project_id uuid,
  currency text DEFAULT 'EGP'::text NOT NULL,
  opening_balance numeric(18,2) DEFAULT 0 NOT NULL,
  is_active boolean DEFAULT true NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  normal_balance text,
  account_category text,
  constraint accounts_account_type_check CHECK (account_type = ANY (ARRAY['cash'::text, 'bank'::text, 'investor_funds'::text, 'project_funds'::text, 'personal'::text, 'asset'::text, 'liability'::text, 'equity'::text, 'revenue'::text, 'expense'::text])),
  constraint accounts_investor_funds_owner_required CHECK (account_type <> 'investor_funds'::text OR owner_person_id IS NOT NULL),
  constraint accounts_normal_balance_check CHECK (normal_balance = ANY (ARRAY['debit'::text, 'credit'::text])),
  constraint accounts_opening_balance_must_be_zero CHECK (opening_balance = 0::numeric),
  constraint accounts_pkey PRIMARY KEY (id),
  constraint accounts_project_funds_project_required CHECK (account_type <> 'project_funds'::text OR project_id IS NOT NULL),
  constraint accounts_revenue_expense_project_required CHECK ((account_type <> ALL (ARRAY['revenue'::text, 'expense'::text])) OR project_id IS NOT NULL)
);

create table public.agreements (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  project_id uuid NOT NULL,
  person_id uuid NOT NULL,
  capital_amount numeric(18,2) NOT NULL,
  investor_profit_allocation_pct numeric(7,4),
  investor_loss_allocation_pct numeric(7,4),
  baba_profit_cut_pct numeric(7,4) DEFAULT 0 NOT NULL,
  agreement_date date DEFAULT CURRENT_DATE NOT NULL,
  valid_from date DEFAULT CURRENT_DATE NOT NULL,
  valid_to date,
  notes text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  is_terminated boolean DEFAULT false NOT NULL,
  constraint agreements_baba_profit_cut_pct_check CHECK (baba_profit_cut_pct >= 0::numeric AND baba_profit_cut_pct <= 100::numeric),
  constraint agreements_capital_amount_check CHECK (capital_amount > 0::numeric),
  constraint agreements_check CHECK (valid_to IS NULL OR valid_to >= valid_from),
  constraint agreements_investor_loss_allocation_pct_check CHECK (investor_loss_allocation_pct >= 0::numeric AND investor_loss_allocation_pct <= 100::numeric),
  constraint agreements_investor_profit_allocation_pct_check CHECK (investor_profit_allocation_pct >= 0::numeric AND investor_profit_allocation_pct <= 100::numeric),
  constraint agreements_pkey PRIMARY KEY (id)
);

create table public.journal_entries (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  entry_number bigint DEFAULT nextval('journal_entries_entry_number_seq'::regclass) NOT NULL,
  entry_date timestamp with time zone DEFAULT now() NOT NULL,
  description text,
  status text DEFAULT 'draft'::text NOT NULL,
  transaction_id uuid,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint journal_entries_entry_number_key UNIQUE (entry_number),
  constraint journal_entries_pkey PRIMARY KEY (id),
  constraint journal_entries_status_check CHECK (status = ANY (ARRAY['draft'::text, 'posted'::text, 'reversed'::text]))
);

create table public.people (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  full_name text NOT NULL,
  phone text,
  notes text,
  is_active boolean DEFAULT true NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint people_pkey PRIMARY KEY (id)
);

create table public.projects (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  project_name text NOT NULL,
  description text,
  status text DEFAULT 'active'::text NOT NULL,
  profit_distribution_method text DEFAULT 'capital'::text NOT NULL,
  loss_distribution_method text DEFAULT 'agreement'::text NOT NULL,
  baba_loss_share_pct numeric(7,4) DEFAULT 0 NOT NULL,
  start_date date,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint projects_baba_loss_share_pct_check CHECK (baba_loss_share_pct >= 0::numeric AND baba_loss_share_pct <= 100::numeric),
  constraint projects_loss_distribution_method_check CHECK (loss_distribution_method = ANY (ARRAY['capital'::text, 'agreement'::text])),
  constraint projects_pkey PRIMARY KEY (id),
  constraint projects_profit_distribution_method_check CHECK (profit_distribution_method = ANY (ARRAY['capital'::text, 'agreement'::text])),
  constraint projects_status_check CHECK (status = ANY (ARRAY['active'::text, 'completed'::text, 'suspended'::text]))
);

create table public.transactions (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  transaction_type text NOT NULL,
  amount numeric(18,2) NOT NULL,
  transaction_date timestamp with time zone DEFAULT now() NOT NULL,
  description text,
  project_id uuid,
  person_id uuid,
  from_account_id uuid,
  to_account_id uuid,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  request_id uuid,
  status text DEFAULT 'active'::text NOT NULL,
  reversal_journal_entry_id uuid,
  replaced_by_transaction_id uuid,
  constraint transactions_amount_check CHECK (amount > 0::numeric),
  constraint transactions_pkey PRIMARY KEY (id),
  constraint transactions_status_check CHECK (status = ANY (ARRAY['active'::text, 'superseded'::text, 'cancelled'::text])),
  constraint transactions_transaction_type_check CHECK (transaction_type = ANY (ARRAY['income'::text, 'expense'::text, 'transfer'::text, 'investment'::text, 'withdrawal'::text, 'profit'::text, 'loss'::text]))
);

create table public.user_profiles (
  user_id uuid NOT NULL,
  full_name text NOT NULL,
  role text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint user_profiles_pkey PRIMARY KEY (user_id),
  constraint user_profiles_role_check CHECK (role = ANY (ARRAY['owner'::text, 'operator'::text]))
);

create table public.audit_logs (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  user_id uuid,
  action text NOT NULL,
  table_name text NOT NULL,
  record_id uuid,
  old_data jsonb,
  new_data jsonb,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint audit_logs_pkey PRIMARY KEY (id)
);

create table public.journal_lines (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  journal_entry_id uuid NOT NULL,
  account_id uuid NOT NULL,
  debit numeric(18,2) DEFAULT 0 NOT NULL,
  credit numeric(18,2) DEFAULT 0 NOT NULL,
  description text,
  constraint journal_lines_check CHECK (debit > 0::numeric AND credit = 0::numeric OR credit > 0::numeric AND debit = 0::numeric),
  constraint journal_lines_credit_check CHECK (credit >= 0::numeric),
  constraint journal_lines_debit_check CHECK (debit >= 0::numeric),
  constraint journal_lines_pkey PRIMARY KEY (id)
);

create table public.project_settlements (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  project_id uuid NOT NULL,
  period_start date NOT NULL,
  period_end date NOT NULL,
  status text DEFAULT 'draft'::text NOT NULL,
  total_project_profit numeric(18,2) DEFAULT 0 NOT NULL,
  total_project_loss numeric(18,2) DEFAULT 0 NOT NULL,
  notes text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  approved_at timestamp with time zone,
  approved_by uuid,
  constraint project_settlements_check CHECK (period_end >= period_start),
  constraint project_settlements_pkey PRIMARY KEY (id),
  constraint project_settlements_project_id_period_start_period_end_key UNIQUE (project_id, period_start, period_end),
  constraint project_settlements_status_check CHECK (status = ANY (ARRAY['draft'::text, 'approved'::text, 'reversed'::text]))
);

create table public.settlement_agreement_snapshots (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  settlement_id uuid NOT NULL,
  person_id uuid NOT NULL,
  original_agreement_id uuid NOT NULL,
  capital_amount numeric(18,2) NOT NULL,
  investor_profit_allocation_pct numeric(7,4) NOT NULL,
  investor_loss_allocation_pct numeric(7,4) NOT NULL,
  baba_profit_cut_pct numeric(7,4) NOT NULL,
  captured_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint settlement_agreement_snapsho_investor_loss_allocation_pct_check CHECK (investor_loss_allocation_pct >= 0::numeric AND investor_loss_allocation_pct <= 100::numeric),
  constraint settlement_agreement_snapsho_investor_profit_allocation_p_check CHECK (investor_profit_allocation_pct >= 0::numeric AND investor_profit_allocation_pct <= 100::numeric),
  constraint settlement_agreement_snapshots_baba_profit_cut_pct_check CHECK (baba_profit_cut_pct >= 0::numeric AND baba_profit_cut_pct <= 100::numeric),
  constraint settlement_agreement_snapshots_capital_amount_check CHECK (capital_amount >= 0::numeric),
  constraint settlement_agreement_snapshots_pkey PRIMARY KEY (id),
  constraint settlement_agreement_snapshots_settlement_id_person_id_key UNIQUE (settlement_id, person_id)
);

create table public.settlement_allocations (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  settlement_id uuid NOT NULL,
  party_type text NOT NULL,
  person_id uuid,
  profit_base_share numeric(18,2) DEFAULT 0 NOT NULL,
  baba_profit_cut numeric(18,2) DEFAULT 0 NOT NULL,
  net_profit_entitlement numeric(18,2) DEFAULT 0 NOT NULL,
  opening_loss_balance numeric(18,2) DEFAULT 0 NOT NULL,
  current_loss_share numeric(18,2) DEFAULT 0 NOT NULL,
  loss_recovered_from_profit numeric(18,2) DEFAULT 0 NOT NULL,
  closing_loss_balance numeric(18,2) DEFAULT 0 NOT NULL,
  net_payable numeric(18,2) DEFAULT 0 NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint settlement_allocations_baba_profit_cut_check CHECK (baba_profit_cut >= 0::numeric),
  constraint settlement_allocations_check CHECK (party_type = 'owner'::text AND person_id IS NULL OR party_type = 'investor'::text AND person_id IS NOT NULL),
  constraint settlement_allocations_check1 CHECK (loss_recovered_from_profit <= (opening_loss_balance + current_loss_share)),
  constraint settlement_allocations_closing_loss_balance_check CHECK (closing_loss_balance >= 0::numeric),
  constraint settlement_allocations_current_loss_share_check CHECK (current_loss_share >= 0::numeric),
  constraint settlement_allocations_loss_recovered_from_profit_check CHECK (loss_recovered_from_profit >= 0::numeric),
  constraint settlement_allocations_net_payable_check CHECK (net_payable >= 0::numeric),
  constraint settlement_allocations_net_profit_entitlement_check CHECK (net_profit_entitlement >= 0::numeric),
  constraint settlement_allocations_opening_loss_balance_check CHECK (opening_loss_balance >= 0::numeric),
  constraint settlement_allocations_party_type_check CHECK (party_type = ANY (ARRAY['owner'::text, 'investor'::text])),
  constraint settlement_allocations_pkey PRIMARY KEY (id),
  constraint settlement_allocations_profit_base_share_check CHECK (profit_base_share >= 0::numeric),
  constraint settlement_allocations_settlement_id_person_id_key UNIQUE (settlement_id, person_id)
);

create table public.settlement_payments (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  allocation_id uuid NOT NULL,
  account_id uuid NOT NULL,
  payment_type text NOT NULL,
  amount numeric(18,2) NOT NULL,
  payment_date timestamp with time zone DEFAULT now() NOT NULL,
  reference_number text,
  notes text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  transaction_id uuid NOT NULL,
  journal_entry_id uuid NOT NULL,
  request_id uuid NOT NULL,
  status text DEFAULT 'completed'::text NOT NULL,
  reversal_journal_entry_id uuid,
  reversed_at timestamp with time zone,
  reversed_by uuid,
  reversal_reason text,
  constraint settlement_payments_amount_check CHECK (amount > 0::numeric),
  constraint settlement_payments_payment_type_check CHECK (payment_type = ANY (ARRAY['profit_payout'::text, 'capital_return'::text, 'loss_contribution'::text, 'other'::text])),
  constraint settlement_payments_pkey PRIMARY KEY (id),
  constraint settlement_payments_status_check CHECK (status = ANY (ARRAY['completed'::text, 'reversed'::text]))
);

create table public.transaction_audit_log (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  transaction_id uuid NOT NULL,
  action text NOT NULL,
  old_data jsonb,
  new_data jsonb,
  reason text NOT NULL,
  performed_by uuid NOT NULL,
  performed_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint transaction_audit_log_action_check CHECK (action = ANY (ARRAY['edited'::text, 'cancelled'::text, 'settlement_payment_created'::text, 'owner_closure_profit_paid'::text])),
  constraint transaction_audit_log_pkey PRIMARY KEY (id)
);

create table public.party_loss_ledger (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  project_id uuid NOT NULL,
  party_type text NOT NULL,
  person_id uuid,
  settlement_id uuid NOT NULL,
  entry_type text NOT NULL,
  amount numeric(18,2) NOT NULL,
  description text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint party_loss_ledger_amount_check CHECK (amount > 0::numeric),
  constraint party_loss_ledger_check CHECK (party_type = 'owner'::text AND person_id IS NULL OR party_type = 'investor'::text AND person_id IS NOT NULL),
  constraint party_loss_ledger_entry_type_check CHECK (entry_type = ANY (ARRAY['loss_created'::text, 'loss_recovered'::text])),
  constraint party_loss_ledger_party_type_check CHECK (party_type = ANY (ARRAY['owner'::text, 'investor'::text])),
  constraint party_loss_ledger_pkey PRIMARY KEY (id)
);

create table public.party_loss_recovery_links (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  recovery_entry_id uuid NOT NULL,
  original_loss_entry_id uuid NOT NULL,
  amount numeric(14,2) NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint chk_different_loss_entries CHECK (recovery_entry_id <> original_loss_entry_id),
  constraint party_loss_recovery_links_amount_check CHECK (amount > 0::numeric),
  constraint party_loss_recovery_links_pkey PRIMARY KEY (id),
  constraint uq_recovery_original_loss UNIQUE (recovery_entry_id, original_loss_entry_id)
);

create table public.project_closure_payments (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  closure_id uuid NOT NULL,
  account_id uuid NOT NULL,
  amount numeric(18,2) NOT NULL,
  payment_date timestamp with time zone DEFAULT now() NOT NULL,
  reference_number text,
  notes text,
  request_id uuid NOT NULL,
  transaction_id uuid NOT NULL,
  journal_entry_id uuid NOT NULL,
  status text DEFAULT 'completed'::text NOT NULL,
  reversal_journal_entry_id uuid,
  reversed_at timestamp with time zone,
  reversed_by uuid,
  reversal_reason text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint project_closure_payments_amount_check CHECK (amount > 0::numeric),
  constraint project_closure_payments_pkey PRIMARY KEY (id),
  constraint project_closure_payments_request_id_key UNIQUE (request_id),
  constraint project_closure_payments_status_check CHECK (status = ANY (ARRAY['completed'::text, 'reversed'::text]))
);

create table public.project_closures (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  project_id uuid NOT NULL,
  final_settlement_id uuid NOT NULL,
  closing_date date NOT NULL,
  capital_returned numeric(18,2) DEFAULT 0 NOT NULL,
  owner_profit_due numeric(18,2) DEFAULT 0 NOT NULL,
  notes text,
  closed_by uuid NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint project_closures_capital_returned_check CHECK (capital_returned >= 0::numeric),
  constraint project_closures_owner_profit_due_check CHECK (owner_profit_due >= 0::numeric),
  constraint project_closures_pkey PRIMARY KEY (id),
  constraint project_closures_project_id_key UNIQUE (project_id)
);

create table public.project_cost_entries (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  project_id uuid NOT NULL,
  cost_type text NOT NULL,
  amount numeric(18,2) NOT NULL,
  cost_date timestamp with time zone DEFAULT now() NOT NULL,
  description text NOT NULL,
  account_id uuid NOT NULL,
  transaction_id uuid NOT NULL,
  request_id uuid NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint project_cost_entries_amount_check CHECK (amount > 0::numeric),
  constraint project_cost_entries_cost_type_check CHECK (cost_type = ANY (ARRAY['land'::text, 'construction'::text, 'engineering'::text, 'permits'::text, 'utilities'::text, 'marketing'::text, 'other'::text])),
  constraint project_cost_entries_pkey PRIMARY KEY (id),
  constraint project_cost_entries_request_id_key UNIQUE (request_id),
  constraint project_cost_entries_transaction_id_key UNIQUE (transaction_id)
);

create table public.project_units (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  project_id uuid NOT NULL,
  unit_code text NOT NULL,
  floor_label text,
  area_m2 numeric(12,2),
  bedrooms integer,
  unit_type text DEFAULT 'apartment'::text NOT NULL,
  status text DEFAULT 'available'::text NOT NULL,
  notes text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint project_units_area_m2_check CHECK (area_m2 IS NULL OR area_m2 > 0::numeric),
  constraint project_units_bedrooms_check CHECK (bedrooms IS NULL OR bedrooms >= 0),
  constraint project_units_pkey PRIMARY KEY (id),
  constraint project_units_project_id_unit_code_key UNIQUE (project_id, unit_code),
  constraint project_units_status_check CHECK (status = ANY (ARRAY['available'::text, 'reserved'::text, 'sold'::text, 'delivered'::text]))
);

create table public.unit_sales (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  unit_id uuid NOT NULL,
  buyer_name text NOT NULL,
  buyer_phone text,
  contract_date date DEFAULT CURRENT_DATE NOT NULL,
  sale_price numeric(18,2) NOT NULL,
  status text DEFAULT 'active'::text NOT NULL,
  notes text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint unit_sales_pkey PRIMARY KEY (id),
  constraint unit_sales_sale_price_check CHECK (sale_price > 0::numeric),
  constraint unit_sales_status_check CHECK (status = ANY (ARRAY['active'::text, 'cancelled'::text])),
  constraint unit_sales_unit_id_key UNIQUE (unit_id)
);

create table public.unit_installment_allocations (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  installment_id uuid NOT NULL,
  receipt_id uuid NOT NULL,
  amount numeric(18,2) NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint unit_installment_allocations_amount_check CHECK (amount > 0::numeric),
  constraint unit_installment_allocations_installment_id_receipt_id_key UNIQUE (installment_id, receipt_id),
  constraint unit_installment_allocations_pkey PRIMARY KEY (id)
);

create table public.unit_installments (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  sale_id uuid NOT NULL,
  installment_no integer NOT NULL,
  due_date date NOT NULL,
  amount numeric(18,2) NOT NULL,
  description text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint unit_installments_amount_check CHECK (amount > 0::numeric),
  constraint unit_installments_installment_no_check CHECK (installment_no > 0),
  constraint unit_installments_pkey PRIMARY KEY (id),
  constraint unit_installments_sale_id_installment_no_key UNIQUE (sale_id, installment_no)
);

create table public.unit_reservation_deposit_applications (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  deposit_id uuid NOT NULL,
  sale_id uuid NOT NULL,
  amount numeric(18,2) NOT NULL,
  receipt_id uuid NOT NULL,
  transaction_id uuid NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint unit_reservation_deposit_applications_amount_check CHECK (amount > 0::numeric),
  constraint unit_reservation_deposit_applications_deposit_id_key UNIQUE (deposit_id),
  constraint unit_reservation_deposit_applications_pkey PRIMARY KEY (id),
  constraint unit_reservation_deposit_applications_receipt_id_key UNIQUE (receipt_id),
  constraint unit_reservation_deposit_applications_transaction_id_key UNIQUE (transaction_id)
);

create table public.unit_reservation_deposit_refunds (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  deposit_id uuid NOT NULL,
  account_id uuid NOT NULL,
  amount numeric(18,2) NOT NULL,
  refund_date timestamp with time zone DEFAULT now() NOT NULL,
  notes text,
  request_id uuid NOT NULL,
  transaction_id uuid NOT NULL,
  created_by uuid DEFAULT auth.uid() NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint unit_reservation_deposit_refunds_amount_check CHECK (amount > 0::numeric),
  constraint unit_reservation_deposit_refunds_pkey PRIMARY KEY (id),
  constraint unit_reservation_deposit_refunds_request_id_key UNIQUE (request_id),
  constraint unit_reservation_deposit_refunds_transaction_id_key UNIQUE (transaction_id)
);

create table public.unit_reservation_deposits (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  reservation_id uuid NOT NULL,
  account_id uuid NOT NULL,
  liability_account_id uuid NOT NULL,
  amount numeric(18,2) NOT NULL,
  receipt_date timestamp with time zone DEFAULT now() NOT NULL,
  notes text,
  request_id uuid NOT NULL,
  transaction_id uuid NOT NULL,
  created_by uuid DEFAULT auth.uid() NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint unit_reservation_deposits_amount_check CHECK (amount > 0::numeric),
  constraint unit_reservation_deposits_pkey PRIMARY KEY (id),
  constraint unit_reservation_deposits_request_id_key UNIQUE (request_id),
  constraint unit_reservation_deposits_transaction_id_key UNIQUE (transaction_id)
);

create table public.unit_reservations (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  unit_id uuid NOT NULL,
  customer_name text NOT NULL,
  customer_phone text,
  reservation_date date DEFAULT CURRENT_DATE NOT NULL,
  deposit_agreed numeric(18,2) DEFAULT 0 NOT NULL,
  notes text,
  status text DEFAULT 'active'::text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint unit_reservations_customer_name_check CHECK (length(btrim(customer_name)) > 0),
  constraint unit_reservations_deposit_agreed_check CHECK (deposit_agreed >= 0::numeric),
  constraint unit_reservations_pkey PRIMARY KEY (id),
  constraint unit_reservations_status_check CHECK (status = ANY (ARRAY['active'::text, 'cancelled'::text, 'converted'::text]))
);

create table public.unit_sale_receipts (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  sale_id uuid NOT NULL,
  account_id uuid NOT NULL,
  amount numeric(18,2) NOT NULL,
  receipt_date timestamp with time zone DEFAULT now() NOT NULL,
  reference_number text,
  notes text,
  request_id uuid NOT NULL,
  transaction_id uuid NOT NULL,
  status text DEFAULT 'completed'::text NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  constraint unit_sale_receipts_amount_check CHECK (amount > 0::numeric),
  constraint unit_sale_receipts_pkey PRIMARY KEY (id),
  constraint unit_sale_receipts_request_id_key UNIQUE (request_id),
  constraint unit_sale_receipts_status_check CHECK (status = ANY (ARRAY['completed'::text, 'reversed'::text])),
  constraint unit_sale_receipts_transaction_id_key UNIQUE (transaction_id)
);
