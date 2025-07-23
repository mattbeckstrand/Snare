-- Test Push Notification with Real Device Token
-- Since your device token is now registered, let's test push delivery

-- Step 1: Send a test push notification to your device
SELECT 
    'Sending Test Push' as test_name,
    send_push_notification(
        '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
        '🎉 Success!',
        'Your device token is working! Push notifications are now connected.',
        'follow',
        jsonb_build_object('test', true, 'device_token_working', true, 'timestamp', NOW()::TEXT),
        1
    ) as result;

-- Step 2: Check if the notification was created in the database
SELECT 
    'Recent Notifications' as test_name,
    id,
    type,
    title,
    message,
    created_at,
    is_read
FROM notifications 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID
AND created_at > NOW() - INTERVAL '5 minutes'
ORDER BY created_at DESC
LIMIT 5; 