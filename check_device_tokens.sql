-- Check if there are any device tokens in the database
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