-- Fix user_favorites table schema
-- This script adds the missing rating column and unique constraint

-- Step 1: Add the missing rating column
ALTER TABLE user_favorites 
ADD COLUMN IF NOT EXISTS rating INTEGER;

-- Step 2: Add item_metadata column if it doesn't exist (for storing additional data)
ALTER TABLE user_favorites 
ADD COLUMN IF NOT EXISTS item_metadata JSONB;

-- Step 3: Add title, artist, album columns for easier querying (if they don't exist)
ALTER TABLE user_favorites 
ADD COLUMN IF NOT EXISTS title TEXT;

ALTER TABLE user_favorites 
ADD COLUMN IF NOT EXISTS artist TEXT;

ALTER TABLE user_favorites 
ADD COLUMN IF NOT EXISTS album TEXT;

-- Step 4: Clean up any existing duplicates before adding unique constraint
-- Keep the most recent record for each (user_id, item_type, item_id) combination
WITH ranked_favorites AS (
    SELECT 
        id,
        user_id,
        item_type,
        item_id,
        ROW_NUMBER() OVER (
            PARTITION BY user_id, item_type, item_id 
            ORDER BY created_at DESC
        ) as rn
    FROM user_favorites
),
duplicates_to_delete AS (
    SELECT id 
    FROM ranked_favorites 
    WHERE rn > 1
)
DELETE FROM user_favorites 
WHERE id IN (SELECT id FROM duplicates_to_delete);

-- Step 5: Add unique constraint to prevent future duplicates
ALTER TABLE user_favorites 
ADD CONSTRAINT user_favorites_user_item_unique 
UNIQUE (user_id, item_type, item_id);

-- Step 6: Create an index for the new constraint (if not automatically created)
CREATE INDEX IF NOT EXISTS user_favorites_unique_idx 
ON user_favorites(user_id, item_type, item_id);

-- Step 7: Verify the changes
-- Uncomment these lines to verify the schema
-- \d user_favorites
-- SELECT COUNT(*) as total_favorites FROM user_favorites;
-- SELECT user_id, item_type, COUNT(*) as count 
-- FROM user_favorites 
-- GROUP BY user_id, item_type 
-- HAVING COUNT(*) > 1; 