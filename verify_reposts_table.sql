-- Verify reposts table exists and has correct structure
-- Run this in your Supabase SQL editor to check the table

-- Check if table exists
SELECT EXISTS (
    SELECT FROM information_schema.tables 
    WHERE table_schema = 'public' 
    AND table_name = 'reposts'
) as table_exists;

-- Check table structure
SELECT 
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_schema = 'public' 
AND table_name = 'reposts'
ORDER BY ordinal_position;

-- Check if there are any reposts in the table
SELECT COUNT(*) as repost_count FROM public.reposts;

-- Check sample reposts (if any exist)
SELECT * FROM public.reposts LIMIT 5;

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
WHERE tablename = 'reposts'; 