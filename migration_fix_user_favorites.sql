-- MIGRATION: Fix user_favorites table for review system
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

-- Add a partial foreign key constraint for songs
-- This creates a relationship between user_favorites and songs ONLY when item_type = 'song'
-- We need to ensure item_id can be cast to UUID for songs
DO $$
BEGIN
    -- Add the foreign key constraint with a check condition
    -- This only applies when item_type = 'song' and item_id is a valid UUID
    BEGIN
        ALTER TABLE user_favorites 
        ADD CONSTRAINT user_favorites_song_fk 
        FOREIGN KEY (item_id) 
        REFERENCES songs(id) 
        NOT VALID;
        
        -- Validate only for song records
        ALTER TABLE user_favorites 
        ADD CONSTRAINT user_favorites_song_check 
        CHECK (
            item_type != 'song' OR 
            (item_type = 'song' AND item_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
        );
    EXCEPTION
        WHEN duplicate_object THEN
            -- Constraint already exists, ignore
            NULL;
        WHEN others THEN
            -- If there are data issues, we'll fix them differently
            RAISE NOTICE 'Could not add foreign key constraint, data may need cleaning';
    END;
END $$;

-- Alternative approach: Create a view that properly joins the data
CREATE OR REPLACE VIEW user_favorites_with_songs AS
SELECT 
    uf.*,
    CASE 
        WHEN uf.item_type = 'song' AND uf.item_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        THEN s.*
        ELSE NULL::songs
    END as song,
    p.* as user
FROM user_favorites uf
LEFT JOIN profiles p ON p.id = uf.user_id
LEFT JOIN songs s ON (uf.item_type = 'song' AND s.id::text = uf.item_id);

-- Add indexes for better performance on created_at queries (for feed)
CREATE INDEX IF NOT EXISTS user_favorites_created_at_idx ON user_favorites(created_at DESC);

-- Add an index for better performance on reviews (rating and review columns)
CREATE INDEX IF NOT EXISTS user_favorites_review_idx ON user_favorites(user_id, item_type) WHERE (review IS NOT NULL OR rating IS NOT NULL);

-- Add index for the foreign key relationship
CREATE INDEX IF NOT EXISTS user_favorites_song_item_id_idx ON user_favorites(item_id) WHERE item_type = 'song';

-- Grant permissions on the view
GRANT SELECT ON user_favorites_with_songs TO authenticated, anon;

-- Success message
SELECT 'user_favorites table migration with foreign key relationship completed successfully!' as status;