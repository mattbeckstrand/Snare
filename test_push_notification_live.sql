-- Live Push Notification Test Script
-- Replace 'YOUR_USER_ID' with an actual user ID from your database

-- First, get your user ID (run this first)
SELECT 
    id,
    display_name,
    username,
    email
FROM profiles 
WHERE email = 'your-email@example.com';  -- Replace with your email

-- Then test the push notification (replace 'YOUR_USER_ID' with the ID from above)
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- Replace with your actual user ID
    'Test Push Notification',
    'This is a test push notification from Snare! 🎵',
    'test',
    '{"test": true, "timestamp": "' || NOW()::TEXT || '"}'::jsonb,
    1
);

-- Check if the notification was created
SELECT 
    n.id,
    n.type,
    n.title,
    n.message,
    n.is_read,
    n.created_at
FROM notifications n
WHERE n.user_id = 'YOUR_USER_ID'::UUID  -- Replace with your actual user ID
ORDER BY n.created_at DESC
LIMIT 5; 