-- Test script for push notifications
-- Replace 'YOUR_USER_ID' with an actual user ID from your database

-- Test sending a push notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- Replace with actual user ID
    'Test Notification',
    'This is a test push notification from Snare!',
    'test',
    '{"test": true, "timestamp": "' || NOW()::TEXT || '"}'::jsonb,
    1
);

-- Check device tokens for a user
SELECT * FROM user_device_tokens WHERE user_id = 'YOUR_USER_ID'::UUID;

-- Get all device tokens (for debugging)
SELECT 
    udt.user_id,
    p.display_name,
    udt.device_token,
    udt.platform,
    udt.created_at
FROM user_device_tokens udt
JOIN profiles p ON udt.user_id = p.id
ORDER BY udt.created_at DESC; 