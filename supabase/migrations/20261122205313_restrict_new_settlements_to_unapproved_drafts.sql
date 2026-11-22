DROP POLICY IF EXISTS authorized_insert_settlements ON public.project_settlements;
CREATE POLICY authorized_insert_settlements
ON public.project_settlements
FOR INSERT
TO authenticated
WITH CHECK (
  public.current_user_role() = ANY (ARRAY['owner'::text, 'operator'::text])
  AND status = 'draft'
  AND approved_at IS NULL
  AND approved_by IS NULL
);
