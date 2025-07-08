-- Check if tables exist
-- Run this in your Supabase SQL Editor to see what tables are available

SELECT 
    table_name,
    table_schema
FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('reviews', 'review_likes', 'review_comments', 'notifications')
ORDER BY table_name;

-- Check if reviews table has the correct structure
SELECT 
    column_name,
    data_type,
    is_nullable
FROM information_schema.columns 
WHERE table_name = 'reviews' 
AND table_schema = 'public'
ORDER BY ordinal_position;

-- Check RLS policies
SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual,
    with_check
FROM pg_policies 
WHERE tablename IN ('reviews', 'review_likes', 'review_comments', 'notifications')
ORDER BY tablename, policyname; 