THIS SHOULD BE A LINTER ERROR-- MIGRATION: Fix user_favorites table for review system
-- Run this in your Supabase SQL Editor to fix the review system

-- First, add the missing columns to the user_favorites table
ALTER TABLE user_favorites 
ADD COLUMN IF NOT EXISTS rating INTEGER CHECK (rating >= 1 AND rating <= 5),
ADD COLUMN IF NOT EXISTS title TEXT,
ADD COLUMN IF NOT EXISTS artist TEXT,
ADD COLUMN IF NOT EXISTS album TEXT,
ADD COLUMN IF NOT EXISTS item_metadata TEXT;

-- Add the unique constraint that the upsert operation expects
-- Note: This will fail if there are duplicate records, so we need to clean those up first
DO $$
BEGIN
    -- First, remove any duplicate records (keeping the most recent one)
    DELETE FROM user_favorites 
    WHERE id NOT IN (
        SELECT DISTINCT ON (user_id, item_type, item_id) id
        FROM user_favorites 
        ORDER BY user_id, item_type, item_id, created_at DESC
    );
    
    -- Now add the unique constraint
    BEGIN
        ALTER TABLE user_favorites 
        ADD CONSTRAINT user_favorites_unique_user_item UNIQUE (user_id, item_type, item_id);
    EXCEPTION
        WHEN duplicate_table THEN
            -- Constraint already exists, ignore
            NULL;
    END;
END $$;

-- Add an index for better performance on created_at queries (for feed)
CREATE INDEX IF NOT EXISTS user_favorites_created_at_idx ON user_favorites(created_at DESC);

-- Add an index for better performance on reviews (rating and review columns)
CREATE INDEX IF NOT EXISTS user_favorites_review_idx ON user_favorites(user_id, item_type) WHERE (review IS NOT NULL OR rating IS NOT NULL);

-- Success message
SELECT 'user_favorites table migration completed successfully!' as status;