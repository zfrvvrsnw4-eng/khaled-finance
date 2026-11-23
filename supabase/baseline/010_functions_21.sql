-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.validate_party_loss_recovery_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    recovery_row public.party_loss_ledger%ROWTYPE;
    original_row public.party_loss_ledger%ROWTYPE;
    already_recovered numeric(14,2);
BEGIN
    SELECT * INTO recovery_row
    FROM public.party_loss_ledger
    WHERE id = NEW.recovery_entry_id;

    SELECT * INTO original_row
    FROM public.party_loss_ledger
    WHERE id = NEW.original_loss_entry_id
    FOR UPDATE;

    IF recovery_row.id IS NULL OR original_row.id IS NULL THEN
        RAISE EXCEPTION 'Loss entry not found';
    END IF;

    IF recovery_row.entry_type <> 'loss_recovered'
       OR original_row.entry_type <> 'loss_created' THEN
        RAISE EXCEPTION 'Invalid loss entry types';
    END IF;

    IF recovery_row.project_id <> original_row.project_id
       OR recovery_row.party_type <> original_row.party_type
       OR recovery_row.person_id IS DISTINCT FROM original_row.person_id THEN
        RAISE EXCEPTION 'Loss entries must belong to the same party and project';
    END IF;

    SELECT COALESCE(SUM(amount), 0)
    INTO already_recovered
    FROM public.party_loss_recovery_links
    WHERE original_loss_entry_id = NEW.original_loss_entry_id
      AND id <> NEW.id;

    IF already_recovered + NEW.amount > original_row.amount THEN
        RAISE EXCEPTION 'Recovery exceeds original loss amount';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_recovery_total()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    recovery_amount numeric(14,2);
    linked_amount numeric(14,2);
BEGIN
    SELECT amount INTO recovery_amount
    FROM public.party_loss_ledger
    WHERE id = NEW.recovery_entry_id
    FOR UPDATE;

    SELECT COALESCE(SUM(amount), 0)
    INTO linked_amount
    FROM public.party_loss_recovery_links
    WHERE recovery_entry_id = NEW.recovery_entry_id
      AND id <> NEW.id;

    IF linked_amount + NEW.amount > recovery_amount THEN
        RAISE EXCEPTION 'Linked recovery exceeds recovery entry amount';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_settlement_recoveries()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.status = 'approved' THEN
        IF EXISTS (
            SELECT 1
            FROM public.party_loss_ledger r
            LEFT JOIN (
                SELECT
                    recovery_entry_id,
                    SUM(amount) AS linked_amount
                FROM public.party_loss_recovery_links
                GROUP BY recovery_entry_id
            ) l ON l.recovery_entry_id = r.id
            WHERE r.settlement_id = NEW.id
              AND r.entry_type = 'loss_recovered'
              AND COALESCE(l.linked_amount, 0) <> r.amount
        ) THEN
            RAISE EXCEPTION
                'Cannot approve settlement: recovery entries are not fully linked';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_unit_installment_allocation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  v_receipt public.unit_sale_receipts%rowtype;
  v_installment public.unit_installments%rowtype;
  v_allocated numeric(18,2);
  v_installment_allocated numeric(18,2);
begin
  select * into v_receipt
  from public.unit_sale_receipts
  where id = new.receipt_id and status = 'completed'
  for update;
  if not found then raise exception 'إيصال التحصيل غير موجود أو غير مكتمل'; end if;

  select * into v_installment
  from public.unit_installments
  where id = new.installment_id
  for update;
  if not found then raise exception 'القسط غير موجود'; end if;

  if not exists (
    select 1 from public.unit_sales s
    where s.id = v_installment.sale_id
      and s.id = v_receipt.sale_id
      and s.status = 'active'
  ) then
    raise exception 'القسط والإيصال لا يتبعان عقد البيع نفسه أو أن العقد غير نشط';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(new.receipt_id::text, 0));
  select coalesce(sum(a.amount),0) into v_allocated
  from public.unit_installment_allocations a
  where a.receipt_id = new.receipt_id
    and (tg_op <> 'UPDATE' or a.id <> new.id);

  if v_allocated + new.amount > v_receipt.amount then
    raise exception 'إجمالي توزيع الإيصال يتجاوز قيمة التحصيل';
  end if;

  select coalesce(sum(a.amount),0) into v_installment_allocated
  from public.unit_installment_allocations a
  where a.installment_id = new.installment_id
    and (tg_op <> 'UPDATE' or a.id <> new.id);

  if v_installment_allocated + new.amount > v_installment.amount then
    raise exception 'إجمالي المسدد للقسط يتجاوز قيمة القسط';
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_unit_installment_amount()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  v_sale public.unit_sales%rowtype;
  v_scheduled numeric(18,2);
begin
  select * into v_sale from public.unit_sales
  where id = new.sale_id and status = 'active'
  for update;
  if not found then raise exception 'لا يمكن جدولة أقساط لعقد غير نشط'; end if;

  perform pg_advisory_xact_lock(hashtextextended(new.sale_id::text, 1));
  select coalesce(sum(i.amount),0) into v_scheduled
  from public.unit_installments i
  where i.sale_id = new.sale_id
    and (tg_op <> 'UPDATE' or i.id <> new.id);

  if v_scheduled + new.amount > v_sale.sale_price then
    raise exception 'إجمالي الأقساط يتجاوز سعر عقد البيع';
  end if;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_unit_sale_receipt()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_sale public.unit_sales%rowtype;
 v_collected numeric(18,2);
begin
 select * into v_sale from public.unit_sales where id=new.sale_id and status='active' for update;
 if not found then raise exception 'عقد بيع الوحدة غير موجود أو ملغي'; end if;
 select coalesce(sum(amount),0) into v_collected
 from public.unit_sale_receipts
 where sale_id=new.sale_id and status='completed';
 if new.status='completed' and v_collected+new.amount>v_sale.sale_price then
  raise exception 'إجمالي التحصيلات سيتجاوز قيمة عقد البيع';
 end if;
 return new;
end;
$function$
;
