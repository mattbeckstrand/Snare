-- Test Fixed Push Notifications
-- Run this after applying all the fixes

-- Step 1: Check device tokens for the test user
SELECT 
    'Device Token Check' as check_type,
    user_id,
    LEFT(device_token, 20) || '...' as token_preview,
    LENGTH(device_token) as token_length,
    CASE 
        WHEN LENGTH(device_token) = 64 AND device_token ~ '^[a-fA-F0-9]+$' THEN '✅ Valid APNs Token'
        ELSE '❌ Invalid Token Format'
    END as token_status,
    created_at
FROM user_device_tokens 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID;

-- Step 2: Test the edge function with valid tokens only
-- This will test the fixed edge function
SELECT send_push_notification(
    '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
    '🔧 Fixed Test',
    'Testing the fixed push notification system',
    'test',
    jsonb_build_object('test', 'fixed_system', 'timestamp', NOW()::TEXT),
    1
);

-- Step 3: Check if we have any invalid tokens to clean up
SELECT 
    'Invalid Tokens Found' as check_type,
    COUNT(*) as invalid_token_count
FROM user_device_tokens 
WHERE LENGTH(device_token) < 64 
   OR device_token ~ '[^a-fA-F0-9]';

-- Step 4: If invalid tokens found, show them
SELECT 
    'Invalid Token Details' as check_type,
    user_id,
    LEFT(device_token, 20) || '...' as token_preview,
    LENGTH(device_token) as token_length,
    created_at
FROM user_device_tokens 
WHERE LENGTH(device_token) < 64 
   OR device_token ~ '[^a-fA-F0-9]'
ORDER BY created_at DESC; 