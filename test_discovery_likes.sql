-- Test script to check discovery_likes table
-- Run this in your Supabase SQL editor to debug the table structure

-- Check if table exists
SELECT EXISTS (
    SELECT FROM information_schema.tables 
    WHERE table_schema = 'public' 
    AND table_name = 'discovery_likes'
) as table_exists;

-- Check table structure
SELECT 
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_schema = 'public' 
AND table_name = 'discovery_likes'
ORDER BY ordinal_position;

-- Check if there are any existing likes
SELECT COUNT(*) as existing_likes FROM discovery_likes;

-- Check RLS policies
SELECT 
    policyname,
    permissive,
    roles,
    cmd,
    qual,
    with_check
FROM pg_policies 
WHERE tablename = 'discovery_likes';

-- Test inserting a sample like (replace with actual UUIDs)
-- INSERT INTO discovery_likes (user_id, discovery_id) 
-- VALUES ('your-user-uuid', 'your-discovery-uuid'); 