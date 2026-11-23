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
