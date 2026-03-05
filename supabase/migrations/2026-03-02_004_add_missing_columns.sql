-- Migration: Add columns expected by Swift models that may be missing
-- Date: 2026-03-02
-- Tier: 2 (Data Integrity) — very low risk, adding nullable columns is metadata-only
-- Rollback: DROP COLUMN IF EXISTS for each added column

-- discovery_comments.edited_at — needed for comment editing support
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'discovery_comments'
    AND column_name = 'edited_at'
  ) THEN
    ALTER TABLE public.discovery_comments ADD COLUMN edited_at timestamptz;
  END IF;
END $$;

-- profiles.primary_music_platform — actively written by AuthService
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'profiles'
    AND column_name = 'primary_music_platform'
  ) THEN
    ALTER TABLE public.profiles ADD COLUMN primary_music_platform text;
  END IF;
END $$;
