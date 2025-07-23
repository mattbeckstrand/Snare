-- Check and Fix Device Token Registration
-- This will help diagnose why the user has no device tokens

-- Step 1: Check current state
SELECT 
    'Current Device Token Status' as check_type,
    COUNT(*) as total_tokens,
    COUNT(DISTINCT user_id) as unique_users
FROM user_device_tokens;

-- Step 2: Check specific user
SELECT 
    'User Token Status' as check_type,
    p.id,
    p.display_name,
    p.username,
    COUNT(udt.device_token) as token_count
FROM profiles p
LEFT JOIN user_device_tokens udt ON p.id = udt.user_id
WHERE p.id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID
GROUP BY p.id, p.display_name, p.username;

-- Step 3: Show all users with their token counts
SELECT 
    'All Users Token Counts' as check_type,
    p.id,
    p.display_name,
    p.username,
    COUNT(udt.device_token) as token_count,
    MAX(udt.created_at) as latest_token
FROM profiles p
LEFT JOIN user_device_tokens udt ON p.id = udt.user_id
GROUP BY p.id, p.display_name, p.username
ORDER BY token_count DESC;

-- Step 4: Check if there are any valid tokens at all
SELECT 
    'Valid Tokens Remaining' as check_type,
    user_id,
    LEFT(device_token, 20) || '...' as token_preview,
    LENGTH(device_token) as token_length,
    created_at
FROM user_device_tokens 
ORDER BY created_at DESC; 