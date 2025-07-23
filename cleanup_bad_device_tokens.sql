-- Clean up bad device tokens
-- This script will help remove invalid device tokens from the database

-- Step 1: Check current device tokens
SELECT 
    'Current Device Tokens' as check_type,
    COUNT(*) as total_tokens,
    COUNT(DISTINCT user_id) as unique_users
FROM user_device_tokens;

-- Step 2: Show device tokens that might be invalid
-- (tokens that are too short or have unusual patterns)
SELECT 
    'Potentially Invalid Tokens' as check_type,
    user_id,
    LEFT(device_token, 20) || '...' as token_preview,
    LENGTH(device_token) as token_length,
    created_at
FROM user_device_tokens 
WHERE LENGTH(device_token) < 64  -- APNs tokens should be 64 characters
   OR device_token ~ '[^a-fA-F0-9]'  -- Should only contain hex characters
ORDER BY created_at DESC;

-- Step 3: Remove potentially invalid tokens
-- WARNING: This will delete tokens that don't look like valid APNs tokens
-- Only run this if you're sure the tokens are invalid
-- DELETE FROM user_device_tokens 
-- WHERE LENGTH(device_token) < 64 
--    OR device_token ~ '[^a-fA-F0-9]';

-- Step 4: Show remaining tokens after cleanup
-- SELECT 
--     'Remaining Tokens After Cleanup' as check_type,
--     COUNT(*) as total_tokens,
--     COUNT(DISTINCT user_id) as unique_users
-- FROM user_device_tokens;

-- Step 5: Test with a specific user
-- Replace 'USER_ID' with an actual user ID
-- SELECT 
--     'Test User Tokens' as check_type,
--     user_id,
--     LEFT(device_token, 20) || '...' as token_preview,
--     LENGTH(device_token) as token_length,
--     created_at
-- FROM user_device_tokens 
-- WHERE user_id = 'USER_ID'::UUID; 