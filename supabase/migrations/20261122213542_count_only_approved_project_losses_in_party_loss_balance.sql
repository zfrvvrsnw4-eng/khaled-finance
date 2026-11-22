CREATE OR REPLACE FUNCTION public.get_party_loss_balance(
  p_project_id uuid,
  p_party_type text,
  p_person_id uuid DEFAULT NULL
)
RETURNS TABLE(total_losses numeric,total_recovered numeric,remaining_loss numeric)
LANGUAGE sql
STABLE
SET search_path TO 'pg_catalog','public','pg_temp'
AS $function$
  WITH losses AS (
    SELECT COALESCE(SUM(l.amount),0) AS total
    FROM public.party_loss_ledger l
    JOIN public.project_settlements s ON s.id=l.settlement_id
    WHERE l.project_id=p_project_id
      AND l.party_type=p_party_type
      AND l.person_id IS NOT DISTINCT FROM p_person_id
      AND l.entry_type='loss_created'
      AND s.status='approved'
  ),
  recoveries AS (
    SELECT COALESCE(SUM(link.amount),0) AS total
    FROM public.party_loss_recovery_links link
    JOIN public.party_loss_ledger recovery ON recovery.id=link.recovery_entry_id
    JOIN public.project_settlements recovery_settlement ON recovery_settlement.id=recovery.settlement_id
    JOIN public.party_loss_ledger original ON original.id=link.original_loss_entry_id
    JOIN public.project_settlements original_settlement ON original_settlement.id=original.settlement_id
    WHERE original.project_id=p_project_id
      AND original.party_type=p_party_type
      AND original.person_id IS NOT DISTINCT FROM p_person_id
      AND original.entry_type='loss_created'
      AND recovery.entry_type='loss_recovered'
      AND recovery_settlement.status='approved'
      AND original_settlement.status='approved'
  )
  SELECT losses.total,recoveries.total,GREATEST(losses.total-recoveries.total,0)
  FROM losses,recoveries;
$function$;
