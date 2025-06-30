-- Fixes and backfills user_favorites to show correct song/artist info for reviews.
-- Run this entire script once in your Supabase SQL Editor.

-- Step 1: Add the missing columns to the user_favorites table.
-- It's safe to run this even if the columns already exist.
ALTER TABLE public.user_favorites
ADD COLUMN IF NOT EXISTS title TEXT,
ADD COLUMN IF NOT EXISTS artist TEXT,
ADD COLUMN IF NOT EXISTS album TEXT;

-- Announce completion of Step 1
SELECT 'Step 1 COMPLETE: Columns title, artist, album ensured on user_favorites table.' as status;

-- Step 2: Backfill data from the item_metadata JSON into the new columns.
-- This populates the new columns for existing reviews.

-- For songs:
UPDATE public.user_favorites
SET
  title = item_metadata->>'title',
  artist = item_metadata->>'artist',
  album = item_metadata->>'album'
WHERE
  item_type = 'song' AND (title IS NULL OR artist IS NULL);

-- For albums:
UPDATE public.user_favorites
SET
  title = item_metadata->>'title',
  artist = item_metadata->>'artist'
WHERE
  item_type = 'album' AND (title IS NULL OR artist IS NULL);

-- For artists:
UPDATE public.user_favorites
SET
  title = item_id -- For artists, the name is stored in item_id
WHERE
  item_type = 'artist' AND title IS NULL;

-- Announce completion of Step 2
SELECT 'Step 2 COMPLETE: Backfill from item_metadata to new columns is done.' as status;

-- Step 3: Verify the backfill.
-- This should return 0 if the backfill was successful.
SELECT COUNT(*) as "reviews_still_missing_title"
FROM public.user_favorites
WHERE
  item_type = 'song'
  AND title IS NULL; 