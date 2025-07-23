-- Remove Invalid Device Tokens
-- This will clean up the test device tokens that are causing BadDeviceToken errors

-- Step 1: Show what we're about to delete
SELECT 
    'Tokens to be removed' as action,
    user_id,
    device_token,
    created_at
FROM user_device_tokens 
WHERE device_token LIKE 'test-device-token-%'
   OR LENGTH(device_token) < 64
   OR device_token ~ '[^a-fA-F0-9]';

-- Step 2: Remove invalid test tokens
DELETE FROM user_device_tokens 
WHERE device_token LIKE 'test-device-token-%'
   OR LENGTH(device_token) < 64
   OR device_token ~ '[^a-fA-F0-9]';

-- Step 3: Verify cleanup
SELECT 
    'Remaining valid tokens' as status,
    COUNT(*) as total_tokens,
    COUNT(DISTINCT user_id) as unique_users
FROM user_device_tokens;

-- Step 4: Show remaining tokens
SELECT 
    'Valid tokens remaining' as status,
    user_id,
    LEFT(device_token, 20) || '...' as token_preview,
    LENGTH(device_token) as token_length,
    created_at
FROM user_device_tokens 
ORDER BY created_at DESC; 