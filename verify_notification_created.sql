-- Verify Notification Created
-- This will check if the notification trigger worked

-- 1. Check if any notifications were created recently
SELECT 
    'Recent Notifications' as check_type,
    id,
    user_id,
    type,
    title,
    message,
    is_read,
    created_at
FROM notifications 
WHERE created_at > NOW() - INTERVAL '10 minutes'
ORDER BY created_at DESC;

-- 2. Check total notification count
SELECT 
    'Total Notifications' as check_type,
    COUNT(*) as total_notifications,
    COUNT(CASE WHEN type = 'like' THEN 1 END) as like_notifications,
    COUNT(CASE WHEN created_at > NOW() - INTERVAL '1 hour' THEN 1 END) as recent_notifications
FROM notifications;

-- 3. Check if Matt Beckstrand has any notifications
SELECT 
    'Matt Beckstrand Notifications' as check_type,
    id,
    type,
    title,
    message,
    is_read,
    created_at
FROM notifications 
WHERE user_id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID
ORDER BY created_at DESC
LIMIT 5;

-- 4. Check if the trigger is working by looking at recent likes
SELECT 
    'Recent Likes' as check_type,
    dl.id,
    dl.user_id as liker_id,
    dl.discovery_id,
    d.title,
    d.user_id as owner_id,
    p.display_name as owner_name,
    dl.created_at
FROM discovery_likes dl
JOIN discoveries d ON dl.discovery_id = d.id
JOIN profiles p ON d.user_id = p.id
WHERE dl.created_at > NOW() - INTERVAL '1 hour'
ORDER BY dl.created_at DESC; 