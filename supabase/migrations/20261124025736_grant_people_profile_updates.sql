BEGIN;
GRANT UPDATE (full_name, phone, notes, is_active)
ON public.people TO authenticated;
COMMIT;
