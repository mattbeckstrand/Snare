-- Test Push Notification Script
-- Replace 'YOUR_USER_ID' with an actual user ID from your database

-- First, let's see what users have device tokens
SELECT 
    udt.user_id,
    p.display_name,
    p.username,
    udt.device_token,
    udt.created_at
FROM user_device_tokens udt
JOIN profiles p ON udt.user_id = p.id
ORDER BY udt.created_at DESC;

-- Test push notification (replace 'YOUR_USER_ID' with actual user ID)
-- SELECT send_push_notification(
--     'YOUR_USER_ID'::UUID,
--     'Test Push Notification',
--     'This is a test push notification from Snare! 🎵',
--     'test',
--     '{"test": true, "timestamp": "' || NOW()::TEXT || '"}'::jsonb,
--     1
-- );

-- Check recent notifications
SELECT 
    n.id,
    n.type,
    n.title,
    n.message,
    n.is_read,
    n.created_at
FROM notifications n
ORDER BY n.created_at DESC
LIMIT 10; 