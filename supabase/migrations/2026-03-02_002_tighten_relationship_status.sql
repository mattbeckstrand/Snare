-- Migration: Tighten user_relationships status CHECK constraint
-- Date: 2026-03-02
-- Tier: 1 (Safe Cleanup) — removes vestigial 'blocked' status value
-- Pre-req: Verify no rows use 'blocked' status before running
-- Rollback: Drop constraint and re-add with ('following', 'pending', 'blocked')

BEGIN;

-- Drop any existing CHECK constraints on the status column
DO $$
DECLARE r record;
BEGIN
  FOR r IN (
    SELECT conname FROM pg_constraint
    WHERE conrelid = 'public.user_relationships'::regclass AND contype = 'c'
      AND pg_get_constraintdef(oid) ILIKE '%status%'
  ) LOOP
    BEGIN
      EXECUTE format('ALTER TABLE public.user_relationships DROP CONSTRAINT %I', r.conname);
    EXCEPTION WHEN others THEN
      NULL;
    END;
  END LOOP;
END $$;

-- Re-add with only values the app uses (blocking is handled by user_blocks table)
ALTER TABLE public.user_relationships
  ADD CONSTRAINT user_relationships_status_check
  CHECK (status IN ('following', 'pending'));

COMMIT;
