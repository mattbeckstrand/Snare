-- Check if reposts table exists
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

-- Check repost data
SELECT 
    id,
    user_id,
    content_type,
    content_id,
    created_at
FROM reposts
ORDER BY created_at DESC
LIMIT 10;

-- Count by content type
SELECT 
    content_type,
    COUNT(*) as count
FROM reposts
GROUP BY content_type; 