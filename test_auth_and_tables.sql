-- Test authentication and table access
-- Run this in your Supabase SQL Editor to diagnose the issue

-- 1. Check if we can access the reviews table as anon
SELECT 'Testing anon access to reviews table' as test;
SELECT COUNT(*) as review_count FROM reviews LIMIT 1;

-- 2. Check if we can access the reviews table as authenticated
SELECT 'Testing authenticated access to reviews table' as test;
-- This will only work if you're authenticated
SELECT COUNT(*) as review_count FROM reviews LIMIT 1;

-- 3. Check the current user context
SELECT 'Current user context:' as info;
SELECT auth.uid() as current_user_id;

-- 4. Check if the reviews table has any data
SELECT 'Reviews table data check:' as info;
SELECT COUNT(*) as total_reviews FROM reviews;
SELECT COUNT(*) as reviews_with_content FROM reviews WHERE review IS NOT NULL OR rating IS NOT NULL;

-- 5. Check RLS is enabled
SELECT 'RLS status:' as info;
SELECT schemaname, tablename, rowsecurity 
FROM pg_tables 
WHERE tablename IN ('reviews', 'review_likes', 'review_comments', 'notifications')
AND schemaname = 'public';

-- 6. Test table structure to understand constraints
SELECT 'Reviews table structure:' as info;
SELECT column_name, data_type, is_nullable, column_default
FROM information_schema.columns 
WHERE table_name = 'reviews' 
AND table_schema = 'public'
ORDER BY ordinal_position;

-- 7. Test a simple select (this should work if authenticated)
SELECT 'Testing select permission:' as test;
SELECT id, user_id, item_type, item_id, title, artist 
FROM reviews 
LIMIT 5; 