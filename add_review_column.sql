-- Migration script to add review column to user_favorites table
-- Run this in your Supabase SQL Editor

-- Add review column to user_favorites table
ALTER TABLE user_favorites 
ADD COLUMN IF NOT EXISTS review TEXT;

-- Add comment to document the column
COMMENT ON COLUMN user_favorites.review IS 'User review/note for the favorite item';

-- Success message
SELECT 'Review column added to user_favorites table successfully!' as status; 