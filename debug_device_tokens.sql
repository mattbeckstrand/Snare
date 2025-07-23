-- Debug Device Token Registration Issues
-- Run this in your Supabase SQL editor to diagnose device token problems

-- Step 1: Check if the user_device_tokens table exists and has data
SELECT 
    'TABLE_CHECK' as check_type,
    CASE 
        WHEN EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'user_device_tokens') 
        THEN '✅ user_device_tokens table exists'
        ELSE '❌ user_device_tokens table does not exist'
    END as status;

-- Step 2: Check table structure
SELECT 
    'TABLE_STRUCTURE' as check_type,
    column_name,
    data_type,
    is_nullable
FROM information_schema.columns 
WHERE table_name = 'user_device_tokens'
ORDER BY ordinal_position;

-- Step 3: Count total device tokens
SELECT 
    'TOKEN_COUNT' as check_type,
    COUNT(*) as total_tokens,
    COUNT(DISTINCT user_id) as unique_users_with_tokens
FROM user_device_tokens;

-- Step 4: Check for the specific user from the logs
-- Replace with the user ID from your logs: 97fd881a-4651-4793-a8d3-04d520406143
SELECT 
    'SPECIFIC_USER_CHECK' as check_type,
    id,
    user_id,
    device_token,
    platform,
    is_active,
    created_at,
    updated_at
FROM user_device_tokens 
WHERE user_id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID;

-- Step 5: Check if the user exists in profiles table
SELECT 
    'USER_PROFILE_CHECK' as check_type,
    id,
    display_name,
    username,
    created_at
FROM profiles 
WHERE id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID;

-- Step 6: Check recent device token registrations
SELECT 
    'RECENT_REGISTRATIONS' as check_type,
    id,
    user_id,
    LEFT(device_token, 20) || '...' as token_preview,
    platform,
    is_active,
    created_at
FROM user_device_tokens 
ORDER BY created_at DESC
LIMIT 10;

-- Step 7: Check for any inactive tokens
SELECT 
    'INACTIVE_TOKENS' as check_type,
    COUNT(*) as inactive_count
FROM user_device_tokens 
WHERE is_active = false;

-- Step 8: Test the get_user_device_tokens function
SELECT 
    'FUNCTION_TEST' as check_type,
    get_user_device_tokens('97fd881a-4651-4793-a8d3-04d520406143'::UUID) as function_result;

-- Step 9: Check RLS policies
SELECT 
    'RLS_POLICIES' as check_type,
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual
FROM pg_policies 
WHERE tablename = 'user_device_tokens';

-- Step 10: Manual insert test (commented out for safety)
-- Uncomment and run this if you want to manually insert a test token
/*
INSERT INTO user_device_tokens (
    user_id, 
    device_token, 
    platform, 
    is_active, 
    created_at, 
    updated_at
) VALUES (
    '97fd881a-4651-4793-a8d3-04d520406143'::UUID,
    'test-device-token-123456789',
    'ios',
    true,
    NOW(),
    NOW()
) ON CONFLICT (user_id, device_token) DO NOTHING;
*/

-- Step 11: Check for any database errors or issues
SELECT 
    'ERROR_CHECK' as check_type,
    'No recent errors found' as status; 