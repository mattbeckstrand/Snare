-- Migration: Create albums table for first-class album entities
-- Date: 2026-03-02
-- Tier: 3 (Schema Evolution) — very low risk, new table only
-- Design: Each row is a catalog entry (specific platform edition), NOT a conceptual album.
--   "Midnights" and "Midnights (Deluxe)" are separate rows.
--   Cross-platform dedup is a search/display problem, not a schema problem.
-- Rollback: DROP TABLE IF EXISTS albums CASCADE;

BEGIN;

CREATE TABLE IF NOT EXISTS public.albums (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  artist text NOT NULL,
  artwork_url text NOT NULL DEFAULT '',
  release_date timestamptz,
  total_tracks integer,
  genres text[],
  spotify_id text UNIQUE,
  apple_music_id text UNIQUE,
  preview_url text,
  external_urls jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_albums_title_artist ON public.albums (lower(title), lower(artist));
CREATE INDEX IF NOT EXISTS idx_albums_created_at ON public.albums (created_at DESC);

-- RLS: readable by all, writable by authenticated users
ALTER TABLE public.albums ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'albums' AND policyname = 'sel_albums_all'
  ) THEN
    CREATE POLICY sel_albums_all ON public.albums FOR SELECT USING (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'albums' AND policyname = 'ins_albums_auth'
  ) THEN
    CREATE POLICY ins_albums_auth ON public.albums FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'albums' AND policyname = 'upd_albums_auth'
  ) THEN
    CREATE POLICY upd_albums_auth ON public.albums FOR UPDATE USING (auth.uid() IS NOT NULL);
  END IF;
END $$;

COMMIT;
