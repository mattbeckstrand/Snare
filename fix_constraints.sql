-- Fix constraint issues in reviews table
-- Run this in your Supabase SQL Editor

-- 1. Check current table structure
SELECT 'Current reviews table structure:' as info;
SELECT column_name, data_type, is_nullable, column_default
FROM information_schema.columns 
WHERE table_name = 'reviews' 
AND table_schema = 'public'
ORDER BY ordinal_position;

-- 2. Add default value for display_order if it doesn't have one
ALTER TABLE reviews 
ALTER COLUMN display_order SET DEFAULT 0;

-- 3. Update any existing NULL display_order values
UPDATE reviews 
SET display_order = 0 
WHERE display_order IS NULL;

-- 4. Ensure display_order is NOT NULL (this should work now with default)
ALTER TABLE reviews 
ALTER COLUMN display_order SET NOT NULL;

-- 5. Check if there are any other constraint issues
SELECT 'Checking for other potential constraint issues:' as info;

-- Check for any NULL values in required columns
SELECT 'Reviews with NULL display_order:' as check_type, COUNT(*) as count
FROM reviews 
WHERE display_order IS NULL
UNION ALL
SELECT 'Reviews with NULL user_id:' as check_type, COUNT(*) as count
FROM reviews 
WHERE user_id IS NULL
UNION ALL
SELECT 'Reviews with NULL item_type:' as check_type, COUNT(*) as count
FROM reviews 
WHERE item_type IS NULL
UNION ALL
SELECT 'Reviews with NULL item_id:' as check_type, COUNT(*) as count
FROM reviews 
WHERE item_id IS NULL;

-- 6. Test insert with proper values (only if authenticated and user exists)
SELECT 'Testing insert with proper values:' as test;
-- Only try to insert if we're authenticated and have a valid user
DO $$
DECLARE
    current_user_id UUID;
BEGIN
    -- Get the current authenticated user ID
    SELECT auth.uid() INTO current_user_id;
    
    -- Only insert if we have a valid user ID
    IF current_user_id IS NOT NULL THEN
        INSERT INTO reviews (
            user_id, 
            item_type, 
            item_id, 
            display_order,
            title, 
            artist
        ) VALUES (
            current_user_id,
            'song', 
            'test-constraint-fix', 
            0,
            'Test Song', 
            'Test Artist'
        ) ON CONFLICT (user_id, item_type, item_id) DO NOTHING;
        
        RAISE NOTICE 'Test insert completed successfully for user: %', current_user_id;
    ELSE
        RAISE NOTICE 'No authenticated user found, skipping test insert';
    END IF;
END $$;

-- 7. Clean up test data (only if it exists)
DELETE FROM reviews 
WHERE item_id = 'test-constraint-fix';

-- 8. Success message
SELECT 'Constraint fixes completed successfully!' as status; 