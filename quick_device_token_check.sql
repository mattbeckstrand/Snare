-- Quick Device Token Diagnostic
-- Run this to check the current state of device tokens

-- Check if the user exists
SELECT 
    'USER_CHECK' as check_type,
    id,
    display_name,
    username,
    created_at
FROM profiles 
WHERE id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID;

-- Check if user has any device tokens
SELECT 
    'DEVICE_TOKENS_CHECK' as check_type,
    COUNT(*) as token_count,
    CASE 
        WHEN COUNT(*) > 0 THEN '✅ User has device tokens'
        ELSE '❌ User has no device tokens - this is the main issue'
    END as status
FROM user_device_tokens 
WHERE user_id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID;

-- Check all device tokens in the system
SELECT 
    'ALL_TOKENS_SUMMARY' as check_type,
    COUNT(*) as total_tokens,
    COUNT(DISTINCT user_id) as unique_users_with_tokens,
    MIN(created_at) as oldest_token,
    MAX(created_at) as newest_token
FROM user_device_tokens;

-- Show recent device token registrations
SELECT 
    'RECENT_TOKENS' as check_type,
    id,
    user_id,
    LEFT(device_token, 20) || '...' as token_preview,
    COALESCE(platform, 'unknown') as platform,
    COALESCE(is_active, true) as is_active,
    created_at
FROM user_device_tokens 
ORDER BY created_at DESC
LIMIT 5; 