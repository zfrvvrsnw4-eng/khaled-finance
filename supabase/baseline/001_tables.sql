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
