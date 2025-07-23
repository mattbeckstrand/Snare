-- Check Recent Edge Function Activity
-- This will help us see if our test push notification was actually sent

-- Step 1: Check if our test notification was created
SELECT 
    'Recent Test Notifications' as check_name,
    id,
    type,
    title,
    message,
    created_at,
    is_read
FROM notifications 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID
AND created_at > NOW() - INTERVAL '10 minutes'
ORDER BY created_at DESC;

-- Step 2: Check if the push notification function was called for our user
-- (This is a manual check - look in Supabase Dashboard → Edge Functions → Logs)
SELECT 
    'Edge Function Logs Check' as instruction,
    'Go to Supabase Dashboard → Edge Functions → send-push-notification → Logs' as step1,
    'Look for logs with user ID: 8e3c4a5a-51ad-4292-bdaa-4ef6820e6948' as step2,
    'Should show "Found device tokens: 2" for your user' as expected_result;

-- Step 3: Manually test the push notification again
SELECT 
    'Manual Test' as test_name,
    send_push_notification(
        '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
        '🔍 Debug Test',
        'Testing push notification delivery - check edge function logs now',
        'follow',
        jsonb_build_object('debug', true, 'user_id', '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948', 'timestamp', NOW()::TEXT),
        1
    ) as result; 