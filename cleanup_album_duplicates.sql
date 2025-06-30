-- Cleanup script for duplicate album favorites
-- This script removes duplicate album entries that may have been created
-- due to inconsistent item_id handling between MusicService and ReviewService

-- First, let's see what duplicates exist (for reference)
-- SELECT 
--     user_id,
--     item_type,
--     COUNT(*) as duplicate_count,
--     STRING_AGG(item_id, ', ') as item_ids
-- FROM user_favorites 
-- WHERE item_type = 'album'
-- GROUP BY user_id, item_type
-- HAVING COUNT(*) > 1;

-- Remove duplicate album entries, keeping only the most recent one for each user
-- This handles cases where the same album was added multiple times due to 
-- the identifier inconsistency between UUID strings and JSON strings

WITH ranked_albums AS (
    SELECT 
        id,
        user_id,
        item_type,
        item_id,
        created_at,
        item_metadata,
        review,
        rating,
        -- Extract album title and artist from metadata for grouping
        COALESCE(
            JSON_EXTRACT(item_metadata, '$.title'), 
            ''
        ) as album_title,
        COALESCE(
            JSON_EXTRACT(item_metadata, '$.artist'), 
            ''
        ) as album_artist,
        ROW_NUMBER() OVER (
            PARTITION BY 
                user_id, 
                item_type,
                COALESCE(JSON_EXTRACT(item_metadata, '$.title'), ''),
                COALESCE(JSON_EXTRACT(item_metadata, '$.artist'), '')
            ORDER BY created_at DESC
        ) as rn
    FROM user_favorites 
    WHERE item_type = 'album'
),
duplicates_to_delete AS (
    SELECT id 
    FROM ranked_albums 
    WHERE rn > 1
)
DELETE FROM user_favorites 
WHERE id IN (SELECT id FROM duplicates_to_delete);

-- Verify cleanup (optional - uncomment to run)
-- SELECT 
--     user_id,
--     COUNT(*) as album_count,
--     STRING_AGG(
--         JSON_EXTRACT(item_metadata, '$.title') || ' by ' || 
--         JSON_EXTRACT(item_metadata, '$.artist'), 
--         ', '
--     ) as albums
-- FROM user_favorites 
-- WHERE item_type = 'album'
-- GROUP BY user_id
-- ORDER BY user_id; 