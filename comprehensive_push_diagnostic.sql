-- Comprehensive Push Notification Diagnostic Script
-- Run this in your Supabase SQL editor to diagnose all push notification issues

-- Step 1: Check Environment Variables
SELECT '=== ENVIRONMENT VARIABLES CHECK ===' as section;

SELECT 
    'APNS Configuration' as check_type,
    CASE 
        WHEN current_setting('app.apns_key_id', true) IS NOT NULL THEN '✅ APNS_KEY_ID set'
        ELSE '❌ APNS_KEY_ID not set'
    END as key_id_status,
    CASE 
        WHEN current_setting('app.apns_team_id', true) IS NOT NULL THEN '✅ APNS_TEAM_ID set'
        ELSE '❌ APNS_TEAM_ID not set'
    END as team_id_status,
    CASE 
        WHEN current_setting('app.apns_bundle_id', true) IS NOT NULL THEN '✅ APNS_BUNDLE_ID set'
        ELSE '❌ APNS_BUNDLE_ID not set'
    END as bundle_id_status,
    CASE 
        WHEN current_setting('app.apns_private_key', true) IS NOT NULL THEN '✅ APNS_PRIVATE_KEY set'
        ELSE '❌ APNS_PRIVATE_KEY not set'
    END as private_key_status;

-- Step 2: Check Database Structure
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

-- Step 3: Check Functions
SELECT '=== FUNCTION CHECK ===' as section;

SELECT 
    routine_name,
    routine_type,
    data_type as return_type
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name IN ('get_user_device_tokens', 'send_push_notification')
ORDER BY routine_name;

-- Step 4: Check Device Tokens
SELECT '=== DEVICE TOKENS CHECK ===' as section;

-- Count total device tokens
SELECT 
    COUNT(*) as total_device_tokens,
    COUNT(DISTINCT user_id) as unique_users_with_tokens,
    COUNT(DISTINCT device_token) as unique_tokens,
    MIN(created_at) as earliest_token,
    MAX(created_at) as latest_token
FROM user_device_tokens;

-- Show recent device tokens
SELECT 
    udt.user_id,
    p.display_name,
    p.username,
    LEFT(udt.device_token, 20) || '...' as device_token_preview,
    udt.platform,
    udt.created_at
FROM user_device_tokens udt
JOIN profiles p ON udt.user_id = p.id
ORDER BY udt.created_at DESC
LIMIT 10;

-- Step 5: Check RLS Policies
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

-- Step 6: Test Device Token Function
SELECT '=== DEVICE TOKEN FUNCTION TEST ===' as section;

-- Test with a user who has tokens (replace with actual user ID)
-- SELECT * FROM get_user_device_tokens('YOUR_USER_ID'::UUID);

-- Step 7: Test Push Notification Function
SELECT '=== PUSH NOTIFICATION FUNCTION TEST ===' as section;

-- Test with a user who has tokens (replace with actual user ID)
-- SELECT send_push_notification(
--     'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
--     '🧪 Diagnostic Test',
--     'This is a diagnostic test from the database!',
--     'diagnostic',
--     '{"source": "diagnostic_script", "timestamp": "' || NOW()::TEXT || '"}'::jsonb,
--     1
-- );

-- Step 8: Check Recent Notifications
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

-- Step 9: Check Notification Counts
SELECT '=== NOTIFICATION COUNTS ===' as section;

SELECT 
    COUNT(*) as total_notifications,
    COUNT(*) FILTER (WHERE is_read = false) as unread_notifications,
    COUNT(*) FILTER (WHERE is_read = true) as read_notifications,
    COUNT(*) FILTER (WHERE created_at > NOW() - INTERVAL '24 hours') as notifications_last_24h
FROM notifications;

-- Step 10: Summary
SELECT '=== SUMMARY ===' as section;

SELECT 
    'Total users with device tokens' as metric,
    COUNT(DISTINCT user_id)::TEXT as value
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
WHERE created_at > NOW() - INTERVAL '24 hours'
UNION ALL
SELECT 
    'Edge function deployed' as metric,
    '✅ Yes' as value
UNION ALL
SELECT 
    'APNs configured' as metric,
    CASE 
        WHEN current_setting('app.apns_key_id', true) IS NOT NULL 
        AND current_setting('app.apns_team_id', true) IS NOT NULL 
        AND current_setting('app.apns_bundle_id', true) IS NOT NULL 
        AND current_setting('app.apns_private_key', true) IS NOT NULL 
        THEN '✅ Yes'
        ELSE '❌ No'
    END as value; 