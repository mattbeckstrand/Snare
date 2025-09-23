-- Migration: scenario details helper RPCs
-- Date: 2025-09-22

-- 1) Return current user's votes for a scenario (submission ids)
CREATE OR REPLACE FUNCTION public.get_user_votes_for_scenario(p_scenario_id UUID)
RETURNS TABLE (submission_id UUID) AS $$
BEGIN
  RETURN QUERY
  SELECT v.submission_id
  FROM public.scenario_votes v
  WHERE v.scenario_id = p_scenario_id AND v.user_id = auth.uid();
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

GRANT EXECUTE ON FUNCTION public.get_user_votes_for_scenario(UUID) TO anon, authenticated;

-- 2) Group submissions by song for a scenario (for efficient UI lists)
CREATE OR REPLACE FUNCTION public.get_scenario_submissions_grouped(p_scenario_id UUID)
RETURNS TABLE (
  song_id UUID,
  song_title TEXT,
  song_artist TEXT,
  artwork_url TEXT,
  submission_ids UUID[],
  submitter_user_ids UUID[],
  submitter_count INT,
  earliest_created_at TIMESTAMPTZ
) AS $$
BEGIN
  RETURN QUERY
  WITH subs AS (
    SELECT s.id AS submission_id, s.song_id, s.user_id, s.created_at
    FROM public.scenario_submissions s
    WHERE s.scenario_id = p_scenario_id
  )
  SELECT 
    so.id as song_id,
    so.title as song_title,
    so.artist as song_artist,
    so.album_art_url as artwork_url,
    ARRAY_AGG(subs.submission_id ORDER BY subs.created_at) as submission_ids,
    ARRAY_AGG(subs.user_id ORDER BY subs.created_at) as submitter_user_ids,
    COUNT(*)::INT as submitter_count,
    MIN(subs.created_at) as earliest_created_at
  FROM subs
  JOIN public.songs so ON so.id = subs.song_id
  GROUP BY so.id, so.title, so.artist, so.album_art_url
  ORDER BY earliest_created_at ASC;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

GRANT EXECUTE ON FUNCTION public.get_scenario_submissions_grouped(UUID) TO anon, authenticated;


