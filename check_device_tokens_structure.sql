-- Check the actual structure of user_device_tokens table
SELECT 'USER_DEVICE_TOKENS TABLE STRUCTURE' as check_type;
SELECT 
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_schema = 'public' 
AND table_name = 'user_device_tokens'
ORDER BY ordinal_position;

-- Check if the table exists and has data
SELECT 'USER_DEVICE_TOKENS DATA' as check_type;
SELECT 
    COUNT(*) as total_records,
    COUNT(DISTINCT user_id) as unique_users,
    COUNT(DISTINCT device_token) as unique_tokens,
    MIN(created_at) as earliest_token,
    MAX(created_at) as latest_token
FROM user_device_tokens;

-- Show sample data
SELECT 'SAMPLE DEVICE TOKENS' as check_type;
SELECT 
    udt.user_id,
    p.display_name,
    p.username,
    LEFT(udt.device_token, 20) || '...' as device_token_preview,
    udt.created_at
FROM user_device_tokens udt
JOIN profiles p ON udt.user_id = p.id
ORDER BY udt.created_at DESC
LIMIT 10; 