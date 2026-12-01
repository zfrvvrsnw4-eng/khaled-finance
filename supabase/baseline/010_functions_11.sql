-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.prevent_overlapping_project_settlements()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.period_start IS NULL OR NEW.period_end IS NULL OR NEW.period_end < NEW.period_start THEN
        RAISE EXCEPTION 'فترة التسوية غير صحيحة';
    END IF;

    IF NEW.status <> 'reversed' THEN
        PERFORM pg_advisory_xact_lock(hashtextextended(NEW.project_id::text, 0));

        IF EXISTS (
            SELECT 1
            FROM public.project_settlements existing
            WHERE existing.project_id = NEW.project_id
              AND existing.id IS DISTINCT FROM NEW.id
              AND existing.status <> 'reversed'
              AND daterange(existing.period_start, existing.period_end, '[]')
                  && daterange(NEW.period_start, NEW.period_end, '[]')
        ) THEN
            RAISE EXCEPTION 'توجد تسوية أخرى تتداخل مع هذه الفترة للمشروع';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.prevent_unsettled_unit_reservation_transition()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare v_deposited numeric(18,2); v_refunded numeric(18,2); v_applied numeric(18,2);
begin
 if old.status='active' and new.status='cancelled' then
   select coalesce((select sum(d.amount) from public.unit_reservation_deposits d where d.reservation_id=old.id),0),
          coalesce((select sum(r.amount) from public.unit_reservation_deposit_refunds r join public.unit_reservation_deposits d on d.id=r.deposit_id where d.reservation_id=old.id),0)
   into v_deposited,v_refunded;
   if v_refunded < v_deposited then raise exception 'لا يمكن إلغاء الحجز قبل رد كامل العربون المحصل. المحصل: %، المردود: %',v_deposited,v_refunded; end if;
 end if;
 if old.status='active' and new.status='converted' then
   select coalesce((select sum(d.amount) from public.unit_reservation_deposits d where d.reservation_id=old.id),0),
          coalesce((select sum(r.amount) from public.unit_reservation_deposit_refunds r join public.unit_reservation_deposits d on d.id=r.deposit_id where d.reservation_id=old.id),0),
          coalesce((select sum(a.amount) from public.unit_reservation_deposit_applications a join public.unit_reservation_deposits d on d.id=a.deposit_id where d.reservation_id=old.id),0)
   into v_deposited,v_refunded,v_applied;
   if v_applied <> v_deposited-v_refunded then
     raise exception 'لا يمكن تحويل الحجز إلى بيع قبل ترحيل صافي العربون بالكامل على عقد البيع. الصافي: %، المرحل: %',v_deposited-v_refunded,v_applied;
   end if;
 end if;
 return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_account_identity_after_posting()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF (
        NEW.account_type IS DISTINCT FROM OLD.account_type
        OR NEW.project_id IS DISTINCT FROM OLD.project_id
        OR NEW.owner_person_id IS DISTINCT FROM OLD.owner_person_id
        OR NEW.currency IS DISTINCT FROM OLD.currency
    ) AND EXISTS (
        SELECT 1
        FROM public.journal_lines jl
        WHERE jl.account_id = OLD.id
    ) THEN
        RAISE EXCEPTION 'لا يمكن تغيير نوع الحساب أو ربطه بعد استخدامه في قيود يومية؛ أنشئ حسابًا جديدًا بدلًا من ذلك';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_approved_loss_recovery_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    related_ids uuid[];
    linked_settlement_id uuid;
    settlement_status text;
BEGIN
    IF TG_OP = 'INSERT' THEN
        related_ids := ARRAY[NEW.recovery_entry_id];
    ELSIF TG_OP = 'UPDATE' THEN
        related_ids := ARRAY[
            OLD.recovery_entry_id,
            NEW.recovery_entry_id
        ];
    ELSE
        related_ids := ARRAY[OLD.recovery_entry_id];
    END IF;

    FOR linked_settlement_id IN
        SELECT DISTINCT settlement_id
        FROM public.party_loss_ledger
        WHERE id = ANY(related_ids)
    LOOP
        SELECT status
        INTO settlement_status
        FROM public.project_settlements
        WHERE id = linked_settlement_id;

        IF settlement_status IN ('approved', 'reversed') THEN
            RAISE EXCEPTION
                'Cannot change recovery links of a finalized settlement';
        END IF;
    END LOOP;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_linked_loss_ledger()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.party_loss_recovery_links
        WHERE recovery_entry_id = OLD.id
           OR original_loss_entry_id = OLD.id
    ) THEN
        RAISE EXCEPTION
            'Cannot modify or delete a loss entry linked to a recovery';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_posted_journal_entry()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF OLD.status = 'posted' THEN
        RAISE EXCEPTION 'Posted journal entries cannot be changed or deleted';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    IF NEW.status NOT IN ('draft', 'posted') THEN
        RAISE EXCEPTION 'Invalid journal entry status transition';
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_posted_journal_lines()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_entry_id uuid;
    v_status text;
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_entry_id := OLD.journal_entry_id;
    ELSE
        v_entry_id := NEW.journal_entry_id;
    END IF;

    SELECT status INTO v_status
    FROM public.journal_entries
    WHERE id = v_entry_id;

    IF v_status = 'posted' THEN
        RAISE EXCEPTION 'Lines of posted entries cannot be changed';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.protect_user_profile_role()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.role IS DISTINCT FROM OLD.role
       AND public.current_user_role() IS DISTINCT FROM 'owner'
    THEN
        RAISE EXCEPTION 'Only owner can change user roles';
    END IF;

    RETURN NEW;
END;
$function$
;
