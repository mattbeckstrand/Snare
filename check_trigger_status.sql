-- Check Trigger Status
-- This will help us understand why notifications aren't being created

-- Check if the discovery like notification trigger exists
SELECT 
    'Discovery Like Trigger' as check_type,
    trigger_name,
    event_manipulation,
    event_object_table,
    action_statement
FROM information_schema.triggers 
WHERE trigger_name = 'discovery_like_notification_trigger';

-- Check if the discovery like notification function exists
SELECT 
    'Discovery Like Function' as check_type,
    routine_name,
    routine_type
FROM information_schema.routines 
WHERE routine_name = 'handle_discovery_like_notification';

-- Check if there are any notifications in the database
SELECT 
    'Notifications Count' as check_type,
    COUNT(*) as total_notifications,
    COUNT(CASE WHEN type = 'like' THEN 1 END) as like_notifications,
    COUNT(CASE WHEN created_at > NOW() - INTERVAL '1 day' THEN 1 END) as recent_notifications
FROM notifications;

-- Check recent notifications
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
ORDER BY created_at DESC 
LIMIT 10;

-- Check if the discovery you liked belongs to another user
SELECT 
    'Discovery Owner Check' as check_type,
    d.id as discovery_id,
    d.user_id as owner_id,
    d.title,
    dl.user_id as liker_id,
    dl.created_at as like_time,
    CASE 
        WHEN d.user_id = dl.user_id THEN 'Self-like (no notification)'
        ELSE 'Should trigger notification'
    END as notification_status
FROM discoveries d
JOIN discovery_likes dl ON d.id = dl.discovery_id
WHERE dl.created_at > NOW() - INTERVAL '1 hour'
ORDER BY dl.created_at DESC; 