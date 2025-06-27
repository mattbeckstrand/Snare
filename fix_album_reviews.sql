-- Fix existing album favorites with inconsistent identifiers
-- This script will help resolve issues where album reviews don't match correctly

-- First, let's see what album favorites exist and their current identifiers
SELECT 
    id,
    user_id,
    item_id,
    review,
    created_at
FROM user_favorites 
WHERE item_type = 'album'
ORDER BY created_at DESC;

-- Note: If you find albums with inconsistent identifiers (different JSON structures),
-- you may need to manually consolidate them or create a more sophisticated migration.
-- For now, this script provides visibility into the current state.

-- To fix specific cases, you would need to:
-- 1. Identify albums with the same title/artist but different item_id values
-- 2. Choose one identifier format and update all related records
-- 3. Ensure the chosen format matches the new createAlbumIdentifier logic

-- Example of how to find potential duplicates:
-- SELECT 
--     title,
--     artist,
--     COUNT(*) as count,
--     array_agg(item_id) as identifiers
-- FROM (
--     SELECT 
--         (item_id::json->>'title') as title,
--         (item_id::json->>'artist') as artist,
--         item_id
--     FROM user_favorites 
--     WHERE item_type = 'album'
-- ) subquery
-- GROUP BY title, artist
-- HAVING COUNT(*) > 1; 