-- Migration script to add review column to user_favorites table
-- Run this in your Supabase SQL Editor

-- Add review column to user_favorites table
ALTER TABLE user_favorites 
ADD COLUMN IF NOT EXISTS review TEXT;

-- Add comment to document the column
COMMENT ON COLUMN user_favorites.review IS 'User review/note for the favorite item';

-- Add unique constraint to user_favorites table to ensure one favorite per user per item
-- This enables upsert operations for reviews to work properly

-- Add unique constraint on user_id, item_type, item_id combination
ALTER TABLE user_favorites 
ADD CONSTRAINT user_favorites_user_item_unique 
UNIQUE (user_id, item_type, item_id);

-- Add index for better performance on the unique constraint
CREATE INDEX IF NOT EXISTS user_favorites_user_item_unique_idx 
ON user_favorites (user_id, item_type, item_id);

-- Success message
SELECT 'Review column added to user_favorites table successfully!' as status; 