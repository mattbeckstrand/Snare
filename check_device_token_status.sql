-- Check Device Token Status
-- This will help us understand if your device token is properly registered

-- Check if your device token exists in the database
SELECT 
    'Device Token Status' as check_type,
    CASE 
        WHEN COUNT(*) > 0 THEN '✅ Device token found in database'
        ELSE '❌ No device tokens found for user'
    END as status,
    COUNT(*) as token_count,
    array_agg(device_token) as device_tokens
FROM user_device_tokens 
WHERE user_id = '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID;

-- Check all device tokens for your user (if any exist)
SELECT 
    'All Device Tokens' as check_type,
    id,
    user_id,
    LEFT(device_token, 20) || '...' as device_token_preview,
    platform,
    created_at,
    updated_at
FROM user_device_tokens 
WHERE user_id = '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID
ORDER BY created_at DESC;

-- Check if the specific token from your logs exists
SELECT 
    'Specific Token Check' as check_type,
    CASE 
        WHEN COUNT(*) > 0 THEN '✅ Your device token is in database'
        ELSE '❌ Your device token is NOT in database'
    END as status
FROM user_device_tokens 
WHERE user_id = '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID
  AND device_token = 'ba9c9cb7be5ba59c8cf5459191e081afca9b02ce5dd86b8aedbca5d0ec11cfe8'; 