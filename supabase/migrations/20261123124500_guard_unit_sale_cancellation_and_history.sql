-- Protect real-estate sale history and prevent cancellation while financial
-- or installment obligations remain unresolved.
create or replace function public.guard_unit_sale_lifecycle()
returns trigger
language plpgsql
security invoker
set search_path = pg_catalog, public, pg_temp
as $function$
begin
  if coalesce(public.current_user_role(),'') not in ('owner','operator') then
    raise exception 'غير مصرح بتغيير حالة عقد البيع';
  end if;

  if tg_op = 'DELETE' then
    raise exception 'حذف عقود البيع ممنوع للحفاظ على السجل التاريخي. استخدم الإلغاء المنضبط بعد تسوية الحركات';
  end if;

  if old.status is distinct from new.status then
    if old.status <> 'active' or new.status <> 'cancelled' then
      raise exception 'تغيير حالة عقد البيع غير مسموح بهذا المسار';
    end if;

    if exists (
      select 1 from public.unit_sale_receipts r
      where r.sale_id = old.id and r.status = 'completed'
    ) then
      raise exception 'لا يمكن إلغاء عقد عليه تحصيلات فعالة. يجب تنفيذ مسار رد/عكس التحصيلات أولًا';
    end if;

    if exists (
      select 1 from public.unit_installments i where i.sale_id = old.id
    ) then
      raise exception 'لا يمكن إلغاء عقد له جدول أقساط. يجب تسوية جدول الأقساط أولًا';
    end if;

    if exists (
      select 1 from public.unit_reservation_deposit_applications a
      where a.sale_id = old.id
    ) then
      raise exception 'لا يمكن إلغاء عقد حُوّل إليه عربون حجز قبل تنفيذ تسوية عكسية معتمدة';
    end if;

    if exists (
      select 1 from public.unit_reservations r
      where r.unit_id = old.unit_id and r.status = 'converted'
    ) then
      raise exception 'لا يمكن إلغاء العقد المرتبط بحجز محوّل قبل إعادة تسوية حالة الحجز';
    end if;
  end if;

  return new;
end;
$function$;

drop trigger if exists trg_guard_unit_sale_lifecycle on public.unit_sales;
create trigger trg_guard_unit_sale_lifecycle
before update of status or delete on public.unit_sales
for each row execute function public.guard_unit_sale_lifecycle();

drop policy if exists unit_sales_delete on public.unit_sales;
revoke delete on public.unit_sales from authenticated, anon;
revoke all on function public.guard_unit_sale_lifecycle() from public, anon, authenticated;