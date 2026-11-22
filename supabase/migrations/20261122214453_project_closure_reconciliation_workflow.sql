CREATE TABLE public.project_closures (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL UNIQUE REFERENCES public.projects(id),
  final_settlement_id uuid NOT NULL REFERENCES public.project_settlements(id),
  closing_date date NOT NULL,
  capital_returned numeric(18,2) NOT NULL DEFAULT 0 CHECK (capital_returned >= 0),
  owner_profit_due numeric(18,2) NOT NULL DEFAULT 0 CHECK (owner_profit_due >= 0),
  notes text,
  closed_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.project_closures ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.project_closures TO authenticated;
CREATE POLICY owner_read_project_closures ON public.project_closures
  FOR SELECT TO authenticated
  USING (public.current_user_role() = 'owner');

CREATE OR REPLACE FUNCTION public.close_project_after_reconciliation(
  p_project_id uuid,
  p_final_settlement_id uuid,
  p_closing_date date,
  p_notes text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
  v_project public.projects%ROWTYPE;
  v_settlement public.project_settlements%ROWTYPE;
  v_closure_id uuid;
  v_capital_outstanding numeric(18,2);
  v_investor_profit_outstanding numeric(18,2);
  v_unrecovered_losses numeric(18,2);
  v_owner_profit_due numeric(18,2);
  v_capital_returned numeric(18,2);
BEGIN
  IF auth.uid() IS NULL OR COALESCE(public.current_user_role(), '') <> 'owner' THEN
    RAISE EXCEPTION 'إقفال المشروع متاح للمالك فقط';
  END IF;
  IF p_project_id IS NULL OR p_final_settlement_id IS NULL OR p_closing_date IS NULL THEN
    RAISE EXCEPTION 'بيانات الإقفال غير مكتملة';
  END IF;

  SELECT * INTO v_project
  FROM public.projects
  WHERE id = p_project_id
  FOR UPDATE;
  IF NOT FOUND OR v_project.status <> 'active' THEN
    RAISE EXCEPTION 'المشروع غير موجود أو ليس نشطًا';
  END IF;

  IF EXISTS (SELECT 1 FROM public.project_closures WHERE project_id = p_project_id) THEN
    RAISE EXCEPTION 'تم إقفال المشروع مسبقًا';
  END IF;

  SELECT * INTO v_settlement
  FROM public.project_settlements
  WHERE id = p_final_settlement_id
    AND project_id = p_project_id
  FOR UPDATE;
  IF NOT FOUND OR v_settlement.status <> 'approved'
     OR v_settlement.period_end <> p_closing_date THEN
    RAISE EXCEPTION 'يجب اختيار تسوية نهائية معتمدة تنتهي في تاريخ الإقفال';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.project_settlements
    WHERE project_id = p_project_id AND status = 'draft'
  ) THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود تسويات مسودة غير معتمدة';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.project_settlements
    WHERE project_id = p_project_id
      AND status = 'approved'
      AND period_end > p_closing_date
  ) THEN
    RAISE EXCEPTION 'توجد تسوية معتمدة بعد تاريخ الإقفال';
  END IF;

  SELECT COALESCE(SUM(CASE
    WHEN transaction_type = 'investment' THEN amount
    WHEN transaction_type = 'withdrawal' THEN -amount
    ELSE 0 END), 0)
  INTO v_capital_outstanding
  FROM public.transactions
  WHERE project_id = p_project_id
    AND status = 'active'
    AND transaction_type IN ('investment','withdrawal');

  IF ABS(v_capital_outstanding) > 0.01 THEN
    RAISE EXCEPTION 'لا يمكن الإقفال قبل إعادة كامل رؤوس أموال المستثمرين. صافي رأس المال المتبقي: %', v_capital_outstanding;
  END IF;

  SELECT COALESCE(SUM(GREATEST(
    a.net_payable - COALESCE((
      SELECT SUM(sp.amount) FROM public.settlement_payments sp
      WHERE sp.allocation_id = a.id
        AND sp.payment_type = 'profit_payout'
        AND sp.status = 'completed'
    ),0), 0)),0)
  INTO v_investor_profit_outstanding
  FROM public.settlement_allocations a
  JOIN public.project_settlements s ON s.id = a.settlement_id
  WHERE s.project_id = p_project_id
    AND s.status = 'approved'
    AND a.party_type = 'investor';

  IF v_investor_profit_outstanding > 0.01 THEN
    RAISE EXCEPTION 'لا يمكن الإقفال قبل صرف مستحقات المستثمرين. المتبقي: %', v_investor_profit_outstanding;
  END IF;

  SELECT COALESCE(SUM(GREATEST(losses.total - recoveries.total,0)),0)
  INTO v_unrecovered_losses
  FROM (
    SELECT l.party_type,l.person_id,SUM(l.amount) total
    FROM public.party_loss_ledger l
    JOIN public.project_settlements s ON s.id=l.settlement_id
    WHERE l.project_id=p_project_id AND l.entry_type='loss_created' AND s.status='approved'
    GROUP BY l.party_type,l.person_id
  ) losses
  LEFT JOIN (
    SELECT original.party_type,original.person_id,SUM(link.amount) total
    FROM public.party_loss_recovery_links link
    JOIN public.party_loss_ledger original ON original.id=link.original_loss_entry_id
    JOIN public.party_loss_ledger recovery ON recovery.id=link.recovery_entry_id
    JOIN public.project_settlements rs ON rs.id=recovery.settlement_id
    JOIN public.project_settlements os ON os.id=original.settlement_id
    WHERE original.project_id=p_project_id
      AND original.entry_type='loss_created'
      AND recovery.entry_type='loss_recovered'
      AND rs.status='approved' AND os.status='approved'
    GROUP BY original.party_type,original.person_id
  ) recoveries USING (party_type,person_id);

  IF v_unrecovered_losses > 0.01 THEN
    RAISE EXCEPTION 'لا يمكن الإقفال مع وجود خسائر غير مستردة على الأطراف. المتبقي: %', v_unrecovered_losses;
  END IF;

  SELECT COALESCE(SUM(a.net_payable),0)
  INTO v_owner_profit_due
  FROM public.settlement_allocations a
  JOIN public.project_settlements s ON s.id=a.settlement_id
  WHERE s.project_id=p_project_id AND s.status='approved' AND a.party_type='owner';

  SELECT COALESCE(SUM(CASE
    WHEN transaction_type='investment' THEN amount
    WHEN transaction_type='withdrawal' THEN -amount
    ELSE 0 END),0)
  INTO v_capital_returned
  FROM public.transactions
  WHERE project_id=p_project_id AND status='active'
    AND transaction_type IN ('investment','withdrawal');

  INSERT INTO public.project_closures(
    project_id,final_settlement_id,closing_date,capital_returned,
    owner_profit_due,notes,closed_by
  ) VALUES (
    p_project_id,p_final_settlement_id,p_closing_date,
    GREATEST(-v_capital_returned,0),v_owner_profit_due,
    NULLIF(btrim(p_notes),''),auth.uid()
  ) RETURNING id INTO v_closure_id;

  UPDATE public.projects SET status='completed' WHERE id=p_project_id AND status='active';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'تعذر تغيير حالة المشروع إلى مكتمل';
  END IF;
  RETURN v_closure_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.close_project_after_reconciliation(uuid,uuid,date,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_project_after_reconciliation(uuid,uuid,date,text) TO authenticated;
