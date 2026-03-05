-- Migration: Add case-insensitive index for artist review lookups
-- Date: 2026-03-02
-- Tier: 3 (Schema Evolution) — very low risk, index only, no data change
-- Rollback: DROP INDEX IF EXISTS idx_reviews_artist_item_id_lower;

CREATE INDEX IF NOT EXISTS idx_reviews_artist_item_id_lower
  ON public.reviews (lower(item_id)) WHERE item_type = 'artist';
