ALTER TABLE public.projects
  ADD COLUMN IF NOT EXISTS project_type text NOT NULL DEFAULT 'other';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'projects_project_type_check'
      AND conrelid = 'public.projects'::regclass
  ) THEN
    ALTER TABLE public.projects
      ADD CONSTRAINT projects_project_type_check
      CHECK (project_type IN ('real_estate', 'commercial', 'other'));
  END IF;
END
$$;

COMMENT ON COLUMN public.projects.project_type IS
  'Project workflow category: real_estate, commercial, or other. Existing projects default to other until classified by an owner.';
