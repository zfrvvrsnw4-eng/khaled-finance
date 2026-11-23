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
