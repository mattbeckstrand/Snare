-- Migration: scenario timeline view and helpful indexes
-- Date: 2025-09-22

-- 1) Helpful composite indexes (idempotent)
CREATE INDEX IF NOT EXISTS idx_user_relationships_pair_status
  ON public.user_relationships (follower_id, following_id, status);

CREATE INDEX IF NOT EXISTS idx_scenario_submissions_scenario_user
  ON public.scenario_submissions (scenario_id, user_id);

-- 2) Create or replace a view that exposes scenarios along with submission_count and user_has_submitted
--    The view respects the current authenticated user via auth.uid() for friends-only and user_has_submitted.
--    Note: underlying RLS on tables still applies.
DROP VIEW IF EXISTS public.scenario_timeline;
CREATE VIEW public.scenario_timeline AS
SELECT
  s.id,
  s.title,
  s.description,
  s.created_at,
  s.expires_at,
  s.is_active,
  s.type,
  s.owner_id,
  s.visibility,
  s.winner_submission_id,
  -- Aggregates
  COALESCE(sub_counts.submission_count, 0) AS submission_count,
  -- Per-user flag using auth.uid()
  EXISTS (
    SELECT 1 FROM public.scenario_submissions ss
    WHERE ss.scenario_id = s.id AND ss.user_id = auth.uid()
  ) AS user_has_submitted
FROM public.scenarios s
LEFT JOIN (
  SELECT scenario_id, COUNT(*)::INT AS submission_count
  FROM public.scenario_submissions
  GROUP BY scenario_id
) sub_counts ON sub_counts.scenario_id = s.id
WHERE
  -- Friends-only gating for user scenarios (system scenarios are always visible)
  (
    s.type = 'system'
    OR s.owner_id = auth.uid()
    OR EXISTS (
      SELECT 1
      FROM public.user_relationships ur
      WHERE ur.follower_id = auth.uid()
        AND ur.following_id = s.owner_id
        AND ur.status = 'following'
    )
  );

-- 3) Convenience comment
COMMENT ON VIEW public.scenario_timeline IS 'Per-user scenario timeline with submission_count and user_has_submitted, gated by following for user-owned scenarios.';

-- 4) Grants
GRANT SELECT ON public.scenario_timeline TO anon, authenticated;


