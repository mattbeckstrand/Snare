-- Migration: Backfill albums table from existing album reviews
-- Date: 2026-03-02
-- Tier: 3 (Schema Evolution) — HIGH RISK, modifies existing data
-- Pre-req: Migration 006 (albums table) deployed. Run during maintenance window with full backup.
-- Rollback: Use _migrated_old_item_id from review metadata to restore original item_id values:
--   UPDATE reviews r
--   SET item_id = r.item_metadata->>'_migrated_old_item_id'
--   WHERE r.item_type = 'album'
--     AND r.item_metadata ? '_migrated_old_item_id';

BEGIN;

-- Step 1: Create album records from review metadata
-- DISTINCT ON (lower(title), lower(artist)) to deduplicate case variants
WITH unique_albums AS (
  SELECT DISTINCT ON (lower(title), lower(artist))
    title,
    artist,
    CASE WHEN item_metadata IS NOT NULL AND item_metadata::text != 'null'
      THEN COALESCE(item_metadata->>'artworkUrl', '') ELSE '' END AS artwork_url,
    CASE WHEN item_metadata IS NOT NULL AND item_metadata::text != 'null'
      THEN NULLIF(item_metadata->>'spotifyId', '') ELSE NULL END AS spotify_id,
    CASE WHEN item_metadata IS NOT NULL AND item_metadata::text != 'null'
      THEN NULLIF(item_metadata->>'appleMusicId', '') ELSE NULL END AS apple_music_id,
    MIN(created_at) OVER (PARTITION BY lower(title), lower(artist)) AS created_at
  FROM public.reviews
  WHERE item_type = 'album' AND title IS NOT NULL AND title != ''
  ORDER BY lower(title), lower(artist), created_at ASC
)
INSERT INTO public.albums (title, artist, artwork_url, spotify_id, apple_music_id, created_at)
SELECT title, artist, artwork_url, spotify_id, apple_music_id, created_at
FROM unique_albums
ON CONFLICT DO NOTHING;

-- Step 2: Update reviews to use canonical album IDs
-- Preserve old item_id in metadata for rollback
UPDATE public.reviews r
SET
  item_id = a.id::text,
  item_metadata = COALESCE(r.item_metadata, '{}'::jsonb) ||
    jsonb_build_object('_migrated_old_item_id', r.item_id)
FROM public.albums a
WHERE r.item_type = 'album'
  AND lower(r.title) = lower(a.title)
  AND lower(r.artist) = lower(a.artist)
  AND r.item_id != a.id::text;

COMMIT;
