-- Comprehensive Push Notification System Test
-- Run this in Supabase SQL Editor to diagnose issues

-- Step 1: Check database structure
SELECT 'Database Structure Check' as test_name;

-- Check if required tables exist
SELECT 
    table_name,
    CASE 
        WHEN table_name = 'user_device_tokens' THEN '✅ Required'
        WHEN table_name = 'notifications' THEN '✅ Required'
        WHEN table_name = 'profiles' THEN '✅ Required'
        ELSE 'ℹ️ Other'
    END as status
FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('user_device_tokens', 'notifications', 'profiles');

-- Step 2: Check device token registration
SELECT 'Device Token Registration' as test_name;

SELECT 
    COUNT(*) as total_tokens,
    COUNT(DISTINCT user_id) as users_with_tokens,
    MIN(created_at) as oldest_token,
    MAX(created_at) as newest_token
FROM user_device_tokens;

-- Step 3: Check notification triggers
SELECT 'Notification Triggers' as test_name;

SELECT 
    trigger_name,
    event_manipulation,
    event_object_table,
    action_statement
FROM information_schema.triggers 
WHERE trigger_schema = 'public'
AND event_object_table IN ('reposts', 'review_likes', 'discovery_likes', 'review_comments', 'discovery_comments');

-- Step 4: Check recent notifications
SELECT 'Recent Notifications' as test_name;

SELECT 
    type,
    COUNT(*) as count,
    MIN(created_at) as oldest,
    MAX(created_at) as newest
FROM notifications 
WHERE created_at > NOW() - INTERVAL '24 hours'
GROUP BY type
ORDER BY count DESC;

-- Step 5: Test push notification function
SELECT 'Push Notification Function Test' as test_name;

-- Get a user with device tokens for testing
WITH test_user AS (
    SELECT user_id 
    FROM user_device_tokens 
    LIMIT 1
)
SELECT 
    CASE 
        WHEN test_user.user_id IS NOT NULL THEN
            send_push_notification(
                test_user.user_id,
                '🧪 System Test',
                'Testing push notification system',
                'test',
                jsonb_build_object('test', true, 'timestamp', NOW()::TEXT),
                1
            )->>'success'
        ELSE 'No users with device tokens found'
    END as test_result
FROM test_user;

-- Step 6: Check edge function deployment
SELECT 'Edge Function Status' as test_name;

-- This will test if the edge function is accessible
SELECT 
    'send-push-notification' as function_name,
    CASE 
        WHEN send_push_notification(
            (SELECT user_id FROM user_device_tokens LIMIT 1),
            '🔧 Function Test',
            'Testing edge function accessibility',
            'test',
            jsonb_build_object('test', 'edge_function'),
            1
        )->>'success' = 'true' THEN '✅ Function accessible'
        ELSE '❌ Function not accessible'
    END as status; 