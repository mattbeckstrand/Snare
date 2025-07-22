-- Comprehensive Push Notification Testing Script
-- Run this in your Supabase SQL editor to test the entire push notification system

-- Step 1: Check if the required tables exist
SELECT 
    table_name,
    CASE 
        WHEN table_name = 'user_device_tokens' THEN '✅ Required for push notifications'
        WHEN table_name = 'notifications' THEN '✅ Required for notification storage'
        WHEN table_name = 'profiles' THEN '✅ Required for user data'
        ELSE 'ℹ️ Other table'
    END as status
FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('user_device_tokens', 'notifications', 'profiles')
ORDER BY table_name;

-- Step 2: Check if functions exist
SELECT 
    routine_name,
    CASE 
        WHEN routine_name = 'send_push_notification' THEN '✅ Required for sending notifications'
        WHEN routine_name = 'get_user_device_tokens' THEN '✅ Required for device token retrieval'
        ELSE 'ℹ️ Other function'
    END as status
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name IN ('send_push_notification', 'get_user_device_tokens')
ORDER BY routine_name;

-- Step 3: Get your user information
-- Option A: If you know your user ID, use this:
-- Replace 'YOUR_USER_ID' with your actual user ID (UUID)
SELECT 
    id,
    display_name,
    username,
    name,
    created_at
FROM profiles 
WHERE id = 'YOUR_USER_ID'::UUID;  -- ⚠️ REPLACE WITH YOUR USER ID

-- Option B: If you know your username, use this:
-- Replace 'your-username' with your actual username
-- SELECT 
--     id,
--     display_name,
--     username,
--     name,
--     created_at
-- FROM profiles 
-- WHERE username = 'your-username';  -- ⚠️ REPLACE WITH YOUR USERNAME

-- Step 4: Check if you have device tokens registered
-- Replace 'YOUR_USER_ID' with the ID from step 3
SELECT 
    id,
    device_token,
    platform,
    created_at,
    updated_at
FROM user_device_tokens 
WHERE user_id = 'YOUR_USER_ID'::UUID;  -- ⚠️ REPLACE WITH YOUR USER ID

-- Step 5: Test the push notification function
-- Replace 'YOUR_USER_ID' with the ID from step 3
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    '🧪 Test Push Notification',
    'This is a comprehensive test of the push notification system! 🎵',
    'test',
    '{"test": true, "timestamp": "' || NOW()::TEXT || '", "source": "comprehensive_test"}'::jsonb,
    1
);

-- Step 6: Check recent notifications
-- Replace 'YOUR_USER_ID' with the ID from step 3
SELECT 
    id,
    type,
    title,
    message,
    is_read,
    created_at,
    expires_at
FROM notifications 
WHERE user_id = 'YOUR_USER_ID'::UUID  -- ⚠️ REPLACE WITH YOUR USER ID
ORDER BY created_at DESC
LIMIT 10;

-- Step 7: Test different notification types
-- Replace 'YOUR_USER_ID' with the ID from step 3

-- Test like notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    '❤️ New Like',
    'Someone liked your review!',
    'like',
    '{"type": "like", "contentType": "review", "contentId": "test-review-123", "likerName": "Test User"}'::jsonb,
    2
);

-- Test comment notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    '💬 New Comment',
    'Someone commented on your review!',
    'comment',
    '{"type": "comment", "contentType": "review", "contentId": "test-review-123", "commenterName": "Test Commenter"}'::jsonb,
    3
);

-- Test follow notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    '👥 New Follower',
    'Someone started following you!',
    'follow',
    '{"type": "follow", "followerName": "Test Follower"}'::jsonb,
    4
);

-- Step 8: Check notification count
-- Replace 'YOUR_USER_ID' with the ID from step 3
SELECT 
    COUNT(*) as total_notifications,
    COUNT(*) FILTER (WHERE is_read = false) as unread_notifications,
    COUNT(*) FILTER (WHERE is_read = true) as read_notifications
FROM notifications 
WHERE user_id = 'YOUR_USER_ID'::UUID;  -- ⚠️ REPLACE WITH YOUR USER ID

-- Step 9: Clean up test notifications (optional)
-- Uncomment the following lines if you want to clean up test notifications
-- DELETE FROM notifications 
-- WHERE user_id = 'YOUR_USER_ID'::UUID 
-- AND title LIKE '%Test%' 
-- AND created_at > NOW() - INTERVAL '1 hour';

-- Step 10: Verify edge function is working
-- This will test if the edge function can be called
SELECT 
    'Edge function test' as test_name,
    CASE 
        WHEN send_push_notification(
            'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
            '🔧 Edge Function Test',
            'Testing if the edge function is working properly',
            'test',
            '{"test": "edge_function"}'::jsonb,
            1
        )->>'success' = 'true' THEN '✅ Edge function working'
        ELSE '❌ Edge function not working'
    END as status; 