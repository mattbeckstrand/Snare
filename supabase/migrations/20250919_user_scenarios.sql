-- Migration: Add user-owned scenarios support (type/owner/visibility/winner)
-- Date: 2025-09-19

-- 1) Extend scenarios with type/owner/visibility/winner columns
ALTER TABLE IF EXISTS public.scenarios
  ADD COLUMN IF NOT EXISTS type TEXT NOT NULL DEFAULT 'system',
  ADD COLUMN IF NOT EXISTS owner_id UUID NULL REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS visibility TEXT NOT NULL DEFAULT 'public',
  ADD COLUMN IF NOT EXISTS winner_submission_id UUID NULL REFERENCES public.scenario_submissions(id) ON DELETE SET NULL;

-- Constraints for enums (soft via CHECK)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.check_constraints 
    WHERE constraint_name = 'scenarios_type_check'
  ) THEN
    ALTER TABLE public.scenarios
      ADD CONSTRAINT scenarios_type_check CHECK (type IN ('system','user'));
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.check_constraints 
    WHERE constraint_name = 'scenarios_visibility_check'
  ) THEN
    ALTER TABLE public.scenarios
      ADD CONSTRAINT scenarios_visibility_check CHECK (visibility IN ('public','friends'));
  END IF;
END $$;

-- 2) Helpful indexes
CREATE INDEX IF NOT EXISTS idx_scenarios_type_created ON public.scenarios (type, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_scenarios_owner_created ON public.scenarios (owner_id, created_at DESC);

-- 3) RLS notes
-- Existing RLS allows broad SELECT for active/recent scenarios. For v1, we rely on client-side gating
-- for friends-only visibility and owner-only winner selection. Tightening RLS to friends-only can be
-- added later with a policy referencing public.user_relationships.


