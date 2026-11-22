REVOKE INSERT ON TABLE public.settlement_allocations FROM authenticated;
DROP POLICY IF EXISTS authorized_insert_allocations ON public.settlement_allocations;

REVOKE INSERT ON TABLE public.settlement_payments FROM authenticated;
DROP POLICY IF EXISTS authorized_insert_payments ON public.settlement_payments;
