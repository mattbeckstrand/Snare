-- MIGRATION: Fix reviews table rating column to support decimal values (half-star ratings)
-- Run this in your Supabase SQL Editor

-- Step 1: Change the rating column from INTEGER to NUMERIC(2,1)
-- This allows values like 1.0, 1.5, 2.0, 2.5, etc.

ALTER TABLE reviews 
ALTER COLUMN rating TYPE NUMERIC(2,1);

-- Step 2: Update the check constraint to allow decimal values
ALTER TABLE reviews 
DROP CONSTRAINT IF EXISTS reviews_rating_check;

ALTER TABLE reviews 
ADD CONSTRAINT reviews_rating_check 
CHECK (rating >= 0.5 AND rating <= 5.0 AND (rating * 2) = FLOOR(rating * 2));

-- Step 3: Update any existing integer ratings to decimal format
-- This converts 1 -> 1.0, 2 -> 2.0, etc.
UPDATE reviews 
SET rating = rating::NUMERIC(2,1) 
WHERE rating IS NOT NULL;

-- Step 4: Verify the changes
SELECT 
    column_name, 
    data_type, 
    numeric_precision, 
    numeric_scale
FROM information_schema.columns 
WHERE table_name = 'reviews' AND column_name = 'rating';

-- Success message
SELECT 'Reviews table rating column updated to support decimal values (0.5 to 5.0 in 0.5 increments)!' as status; 