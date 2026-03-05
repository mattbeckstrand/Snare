-- Migration: Convert discoveries.metadata from text to jsonb
-- Date: 2026-03-02
-- Tier: 2 (Data Integrity) — medium risk, column rename is the critical moment
-- Pre-req: Verify all non-empty metadata values start with '{' (valid JSON)
-- Rollback:
--   ALTER TABLE discoveries RENAME COLUMN metadata TO metadata_jsonb_new;
--   ALTER TABLE discoveries RENAME COLUMN metadata_text_deprecated TO metadata;
--   ALTER TABLE discoveries DROP COLUMN IF EXISTS metadata_jsonb_new;

BEGIN;

-- Step 1: Add new jsonb column
ALTER TABLE public.discoveries ADD COLUMN IF NOT EXISTS metadata_jsonb jsonb;

-- Step 2: Backfill — convert valid JSON text to jsonb
UPDATE public.discoveries
SET metadata_jsonb = CASE
  WHEN metadata IS NOT NULL AND metadata != '' THEN metadata::jsonb
  ELSE NULL
END
WHERE metadata_jsonb IS NULL;

-- Step 3: Swap columns
ALTER TABLE public.discoveries RENAME COLUMN metadata TO metadata_text_deprecated;
ALTER TABLE public.discoveries RENAME COLUMN metadata_jsonb TO metadata;

COMMIT;
