-- Deep Diagnostic for Push Notification Issues
-- Run this to identify why notifications aren't reaching phones

-- 1. Check if device tokens are actually saved
SELECT 'DEVICE TOKENS ANALYSIS' as check_type;
SELECT 
    udt.user_id,
    p.display_name,
    p.username,
    udt.device_token,
    udt.created_at,
    udt.updated_at
FROM user_device_tokens udt
JOIN profiles p ON udt.user_id = p.id
ORDER BY udt.created_at DESC;

-- 2. Check if notifications are being created in database
SELECT 'RECENT NOTIFICATIONS' as check_type;
SELECT 
    n.id,
    n.user_id,
    p.display_name,
    p.username,
    n.type,
    n.title,
    n.message,
    n.is_read,
    n.created_at,
    n.data
FROM notifications n
JOIN profiles p ON n.user_id = p.id
WHERE n.created_at > NOW() - INTERVAL '24 hours'
ORDER BY n.created_at DESC
LIMIT 20;

-- 3. Check notification settings for users
SELECT 'NOTIFICATION SETTINGS' as check_type;
SELECT 
    p.id,
    p.display_name,
    p.username,
    p.notification_settings
FROM profiles p
WHERE p.notification_settings IS NOT NULL
ORDER BY p.display_name;

-- 4. Check if edge function is being called (look for recent logs)
SELECT 'EDGE FUNCTION STATUS' as check_type;
-- Note: This requires checking Supabase dashboard logs manually
-- Go to: Supabase Dashboard > Edge Functions > send-push-notification > Logs

-- 5. Test notification creation manually
SELECT 'MANUAL NOTIFICATION TEST' as check_type;
-- This will create a test notification for your user ID
DO $$
DECLARE
    test_user_id UUID := '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID;
    test_notification_id UUID;
BEGIN
    -- Create a test notification
    INSERT INTO notifications (
        user_id,
        type,
        title,
        message,
        data,
        is_read,
        created_at,
        expires_at
    ) VALUES (
        test_user_id,
        'test',
        'Test Notification',
        'This is a manual test notification to verify the system is working.',
        '{"test": true, "manual": true}'::jsonb,
        false,
        NOW(),
        NOW() + INTERVAL '30 days'
    ) RETURNING id INTO test_notification_id;
    
    RAISE NOTICE '✅ Test notification created with ID: %', test_notification_id;
    
    -- Check if user has device tokens
    IF EXISTS (SELECT 1 FROM user_device_tokens WHERE user_id = test_user_id) THEN
        RAISE NOTICE '✅ User has device tokens - push notification should be sent';
    ELSE
        RAISE NOTICE '❌ User has no device tokens - push notification will fail';
    END IF;
    
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '❌ Failed to create test notification: %', SQLERRM;
END $$;

-- 6. Check for any failed notification attempts
SELECT 'FAILED NOTIFICATION ANALYSIS' as check_type;
-- Look for notifications that might have failed to send
SELECT 
    COUNT(*) as total_notifications,
    COUNT(CASE WHEN data->>'error' IS NOT NULL THEN 1 END) as failed_notifications,
    COUNT(CASE WHEN data->>'sent' = 'false' THEN 1 END) as unsent_notifications
FROM notifications 
WHERE created_at > NOW() - INTERVAL '24 hours';

-- 7. Check user activity and engagement
SELECT 'USER ACTIVITY ANALYSIS' as check_type;
SELECT 
    p.id,
    p.display_name,
    p.username,
    p.created_at as profile_created,
    COUNT(DISTINCT udt.device_token) as device_token_count,
    COUNT(n.id) as notification_count,
    MAX(n.created_at) as last_notification
FROM profiles p
LEFT JOIN user_device_tokens udt ON p.id = udt.user_id
LEFT JOIN notifications n ON p.id = n.user_id
WHERE p.created_at > NOW() - INTERVAL '7 days'
GROUP BY p.id, p.display_name, p.username, p.created_at
ORDER BY p.created_at DESC;

-- 8. Check if the reposts table has data
SELECT 'REPOSTS ANALYSIS' as check_type;
SELECT 
    COUNT(*) as total_reposts,
    COUNT(DISTINCT user_id) as unique_reposters,
    COUNT(DISTINCT content_id) as unique_content_reposted,
    MIN(created_at) as first_repost,
    MAX(created_at) as last_repost
FROM reposts;

-- 9. Check if likes tables have data
SELECT 'LIKES ANALYSIS' as check_type;
SELECT 
    'review_likes' as table_name,
    COUNT(*) as total_likes,
    COUNT(DISTINCT user_id) as unique_likers,
    COUNT(DISTINCT review_id) as unique_reviews_liked
FROM review_likes
UNION ALL
SELECT 
    'discovery_likes' as table_name,
    COUNT(*) as total_likes,
    COUNT(DISTINCT user_id) as unique_likers,
    COUNT(DISTINCT discovery_id) as unique_discoveries_liked
FROM discovery_likes;

-- 10. Check if comments tables have data
SELECT 'COMMENTS ANALYSIS' as check_type;
SELECT 
    'review_comments' as table_name,
    COUNT(*) as total_comments,
    COUNT(DISTINCT author_id) as unique_commenters,
    COUNT(DISTINCT review_id) as unique_reviews_commented
FROM review_comments
UNION ALL
SELECT 
    'discovery_comments' as table_name,
    COUNT(*) as total_comments,
    COUNT(DISTINCT author_id) as unique_commenters,
    COUNT(DISTINCT discovery_id) as unique_discoveries_commented
FROM discovery_comments;

-- 11. Final diagnostic summary
SELECT 'DIAGNOSTIC SUMMARY' as check_type;
SELECT 
    (SELECT COUNT(*) FROM user_device_tokens) as device_tokens_total,
    (SELECT COUNT(DISTINCT user_id) FROM user_device_tokens) as users_with_tokens,
    (SELECT COUNT(*) FROM notifications WHERE created_at > NOW() - INTERVAL '24 hours') as notifications_last_24h,
    (SELECT COUNT(*) FROM reposts WHERE created_at > NOW() - INTERVAL '24 hours') as reposts_last_24h,
    (SELECT COUNT(*) FROM review_likes WHERE created_at > NOW() - INTERVAL '24 hours') as review_likes_last_24h,
    (SELECT COUNT(*) FROM discovery_likes WHERE created_at > NOW() - INTERVAL '24 hours') as discovery_likes_last_24h,
    (SELECT COUNT(*) FROM review_comments WHERE created_at > NOW() - INTERVAL '24 hours') as review_comments_last_24h,
    (SELECT COUNT(*) FROM discovery_comments WHERE created_at > NOW() - INTERVAL '24 hours') as discovery_comments_last_24h; 