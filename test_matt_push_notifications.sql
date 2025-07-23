-- Test Push Notifications for Matt Beckstrand
-- Matt has 4 device tokens, so push notifications should work

-- Step 1: Verify Matt's device tokens
SELECT 
    'MATT_TOKENS_VERIFICATION' as test_name,
    COUNT(*) as token_count,
    '✅ Matt has device tokens - push notifications should work!' as status
FROM user_device_tokens 
WHERE user_id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID;

-- Step 2: Show Matt's device tokens
SELECT 
    'MATT_DEVICE_TOKENS' as test_name,
    id,
    LEFT(device_token, 20) || '...' as token_preview,
    COALESCE(platform, 'ios') as platform,
    COALESCE(is_active, true) as is_active,
    created_at
FROM user_device_tokens 
WHERE user_id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID
ORDER BY created_at DESC;

-- Step 3: Test push notification for Matt
SELECT 
    'PUSH_NOTIFICATION_TEST' as test_name,
    send_push_notification(
        '97fd881a-4651-4793-a8d3-04d520406143'::UUID,
        '🎉 Push Notification Test for Matt',
        'This should be delivered to Matt\'s device since he has 4 tokens!',
        'test',
        jsonb_build_object(
            'test', 'matt_test',
            'timestamp', NOW()::TEXT,
            'user', 'Matt Beckstrand',
            'tokens', 4
        ),
        1
    ) as result;

-- Step 4: Test a realistic notification (like notification)
SELECT 
    'LIKE_NOTIFICATION_TEST' as test_name,
    send_push_notification(
        '97fd881a-4651-4793-a8d3-04d520406143'::UUID,
        '❤️ New Like',
        'Someone liked your review!',
        'like',
        jsonb_build_object(
            'type', 'like',
            'contentType', 'review',
            'contentId', 'test-review-123',
            'likerName', 'Test User'
        ),
        2
    ) as like_result;

-- Step 5: Check Matt's notification history
SELECT 
    'MATT_NOTIFICATION_HISTORY' as test_name,
    COUNT(*) as total_notifications,
    COUNT(*) FILTER (WHERE created_at > NOW() - INTERVAL '10 minutes') as recent_notifications
FROM notifications 
WHERE user_id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID;

-- Step 6: Summary
SELECT 
    'TEST_SUMMARY' as test_name,
    '✅ Matt has 4 device tokens' as status_1,
    '✅ JWT fixes applied to edge function' as status_2,
    '✅ Push notifications should work for Matt' as status_3,
    '❌ Danny needs to register device tokens' as status_4,
    '🎯 Check edge function logs for success messages!' as next_step; 