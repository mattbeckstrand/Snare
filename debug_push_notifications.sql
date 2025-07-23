-- Push Notification Debug Script
-- Run this in your Supabase SQL editor to diagnose push notification issues

-- Step 1: Check database structure
SELECT '=== DATABASE STRUCTURE CHECK ===' as section;

-- Check if user_device_tokens table exists and has correct structure
SELECT 
    table_name,
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_name = 'user_device_tokens'
ORDER BY ordinal_position;

-- Step 2: Check if functions exist
SELECT '=== FUNCTION CHECK ===' as section;

SELECT 
    routine_name,
    routine_type,
    data_type as return_type
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name IN ('get_user_device_tokens', 'send_push_notification')
ORDER BY routine_name;

-- Step 3: Check device tokens (replace YOUR_USER_ID with your actual user ID)
SELECT '=== DEVICE TOKENS CHECK ===' as section;

-- First, let's see all users with device tokens
SELECT 
    p.id,
    p.display_name,
    p.username,
    COUNT(udt.device_token) as token_count,
    MAX(udt.created_at) as latest_token
FROM profiles p
LEFT JOIN user_device_tokens udt ON p.id = udt.user_id
GROUP BY p.id, p.display_name, p.username
HAVING COUNT(udt.device_token) > 0
ORDER BY latest_token DESC;

-- Step 4: Test push notification function (replace YOUR_USER_ID)
SELECT '=== PUSH NOTIFICATION TEST ===' as section;

-- Test with a specific user (replace with your user ID)
-- SELECT send_push_notification(
--     'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
--     '🧪 Debug Test Notification',
--     'This is a debug test from the database!',
--     'debug_test',
--     '{"source": "debug_script", "timestamp": "' || NOW()::TEXT || '"}'::jsonb,
--     1
-- );

-- Step 5: Check recent notifications
SELECT '=== RECENT NOTIFICATIONS ===' as section;

SELECT 
    n.id,
    n.user_id,
    p.display_name,
    n.type,
    n.title,
    n.message,
    n.is_read,
    n.created_at
FROM notifications n
JOIN profiles p ON n.user_id = p.id
ORDER BY n.created_at DESC
LIMIT 10;

-- Step 6: Check RLS policies
SELECT '=== RLS POLICIES ===' as section;

SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual,
    with_check
FROM pg_policies 
WHERE tablename = 'user_device_tokens';

-- Step 7: Check indexes
SELECT '=== INDEXES ===' as section;

SELECT 
    indexname,
    indexdef
FROM pg_indexes 
WHERE tablename = 'user_device_tokens';

-- Step 8: Test device token retrieval function
SELECT '=== DEVICE TOKEN FUNCTION TEST ===' as section;

-- Test with a user who has tokens (replace with actual user ID)
-- SELECT * FROM get_user_device_tokens('YOUR_USER_ID'::UUID);

-- Step 9: Summary
SELECT '=== SUMMARY ===' as section;

SELECT 
    'Total users with device tokens' as metric,
    COUNT(DISTINCT user_id) as value
FROM user_device_tokens
UNION ALL
SELECT 
    'Total device tokens' as metric,
    COUNT(*)::TEXT as value
FROM user_device_tokens
UNION ALL
SELECT 
    'Recent notifications (last 24h)' as metric,
    COUNT(*)::TEXT as value
FROM notifications 
WHERE created_at > NOW() - INTERVAL '24 hours'; 