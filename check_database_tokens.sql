-- Check if any device tokens exist in the database
SELECT 
    COUNT(*) as total_tokens,
    COUNT(DISTINCT user_id) as unique_users
FROM user_device_tokens;

-- Show all device tokens (first 20 characters for privacy)
SELECT 
    user_id,
    LEFT(device_token, 20) || '...' as device_token_preview,
    is_active,
    created_at
FROM user_device_tokens
ORDER BY created_at DESC
LIMIT 10;

-- Check if the specific user has any tokens
SELECT 
    user_id,
    LEFT(device_token, 20) || '...' as device_token_preview,
    is_active,
    created_at
FROM user_device_tokens
WHERE user_id = '97FD881A-4651-4793-A8D3-04D520406143'; 