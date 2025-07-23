-- Check Push Notification Delivery
-- This will help us see if notifications are being sent to the edge function

-- Step 1: Check if any notifications have been sent via push
SELECT 
    'Recent Notifications Analysis' as test_name;

-- Look at recent notifications and see if they have push-related data
SELECT 
    id,
    type,
    title,
    message,
    created_at,
    is_read,
    -- Check if there's any indication of push delivery
    CASE 
        WHEN data ? 'push_sent' THEN '✅ Push sent'
        WHEN data ? 'push_failed' THEN '❌ Push failed'
        ELSE '❓ No push status'
    END as push_status
FROM notifications 
WHERE created_at > NOW() - INTERVAL '1 hour'
ORDER BY created_at DESC
LIMIT 10;

-- Step 2: Test manual push notification to a user with device tokens
SELECT 
    'Manual Push Test' as test_name;

-- Get a user with device tokens and send a test notification
WITH test_user AS (
    SELECT user_id 
    FROM user_device_tokens 
    ORDER BY updated_at DESC
    LIMIT 1
)
SELECT 
    'Testing push to user: ' || test_user.user_id as test_info,
    send_push_notification(
        test_user.user_id,
        '🔔 Manual Test',
        'This is a manual test notification from database',
        'test',
        jsonb_build_object('test', true, 'manual', true, 'timestamp', NOW()::TEXT),
        1
    ) as result
FROM test_user;

-- Step 3: Check edge function logs (if available)
SELECT 
    'Edge Function Logs' as test_name,
    'Check Supabase Dashboard → Edge Functions → send-push-notification → Logs' as instruction;

-- Step 4: Check if notifications are being processed by the edge function
SELECT 
    'Notification Processing Check' as test_name;

-- Look for any patterns in notification creation vs delivery
SELECT 
    type,
    COUNT(*) as total_created,
    COUNT(*) FILTER (WHERE created_at > NOW() - INTERVAL '1 hour') as created_last_hour,
    MIN(created_at) as first_created,
    MAX(created_at) as last_created
FROM notifications 
WHERE created_at > NOW() - INTERVAL '24 hours'
GROUP BY type
ORDER BY created_last_hour DESC; 