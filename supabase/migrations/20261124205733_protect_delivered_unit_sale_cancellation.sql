CREATE OR REPLACE FUNCTION public.guard_unit_sale_lifecycle()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $function$
BEGIN
  IF COALESCE(public.current_user_role(),'') NOT IN ('owner','operator') THEN
    RAISE EXCEPTION 'غير مصرح بتغيير حالة عقد البيع';
  END IF;
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'حذف عقود البيع ممنوع للحفاظ على السجل التاريخي. استخدم الإلغاء المنضبط بعد تسوية الحركات';
  END IF;
  IF OLD.status IS DISTINCT FROM NEW.status THEN
    IF OLD.status <> 'active' OR NEW.status <> 'cancelled' THEN
      RAISE EXCEPTION 'تغيير حالة عقد البيع غير مسموح بهذا المسار';
    END IF;
    IF EXISTS (SELECT 1 FROM public.project_units u WHERE u.id=OLD.unit_id AND u.status='delivered') THEN
      RAISE EXCEPTION 'لا يمكن إلغاء عقد وحدة تم تسليمها قبل تسوية إجراء التسليم أولًا';
    END IF;
    IF EXISTS (SELECT 1 FROM public.unit_sale_receipts r WHERE r.sale_id=OLD.id AND r.status='completed') THEN
      RAISE EXCEPTION 'لا يمكن إلغاء العقد قبل رد أو عكس جميع التحصيلات';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
