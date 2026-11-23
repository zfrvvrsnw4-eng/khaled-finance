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
