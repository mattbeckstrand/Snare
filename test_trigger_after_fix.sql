-- Test Trigger After Fix
-- This will test if the notification triggers are working after the fix

-- 1. Check if triggers were created
SELECT 
    'Trigger Status' as check_type,
    trigger_name,
    event_manipulation,
    event_object_table
FROM information_schema.triggers 
WHERE trigger_name IN ('discovery_like_notification_trigger', 'review_like_notification_trigger');

-- 2. Check if functions were created
SELECT 
    'Function Status' as check_type,
    routine_name,
    routine_type
FROM information_schema.routines 
WHERE routine_name IN ('handle_discovery_like_notification', 'handle_review_like_notification');

-- 3. Count notifications before test
SELECT 
    'Notifications Before Test' as check_type,
    COUNT(*) as total_notifications,
    COUNT(CASE WHEN type = 'like' THEN 1 END) as like_notifications
FROM notifications;

-- 4. Find a discovery you haven't liked yet
SELECT 
    'Available to Like' as check_type,
    d.id as discovery_id,
    d.title,
    p.display_name as owner_name,
    CASE 
        WHEN dl.user_id IS NOT NULL THEN 'Already liked'
        ELSE 'Not liked yet'
    END as like_status
FROM discoveries d
JOIN profiles p ON d.user_id = p.id
LEFT JOIN discovery_likes dl ON d.id = dl.discovery_id AND dl.user_id = '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID
WHERE d.user_id != '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID
ORDER BY dl.user_id NULLS FIRST, d.created_at DESC
LIMIT 5;

-- 5. Manually test the trigger by inserting a like (use a discovery you haven't liked)
-- Replace DISCOVERY_ID with one from the list above that shows "Not liked yet"
-- INSERT INTO discovery_likes (user_id, discovery_id) 
-- VALUES ('8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID, 'DISCOVERY_ID_HERE'::UUID);

-- 6. Check if notification was created
SELECT 
    'Notifications After Test' as check_type,
    id,
    user_id,
    type,
    title,
    message,
    created_at
FROM notifications 
WHERE created_at > NOW() - INTERVAL '2 minutes'
ORDER BY created_at DESC;

-- 7. Check if push notification was sent (check edge function logs)
SELECT 
    'Test Complete' as check_type,
    'Check Supabase Edge Function logs for push notification activity' as message; 