-- Debug Push Notification Process
-- This will help us identify where the push notification is failing

-- Step 1: Check your account and device tokens
SELECT 
    'Step 1: Account Check' as debug_step,
    u.id,
    u.email,
    p.display_name,
    p.username
FROM auth.users u
LEFT JOIN profiles p ON u.id = p.id
WHERE u.email = 'jackqcook@gmail.com';

-- Step 2: Check device token registration
SELECT 
    'Step 2: Device Tokens' as debug_step,
    COUNT(*) as token_count,
    COUNT(DISTINCT device_token) as unique_tokens,
    MIN(created_at) as oldest_token,
    MAX(created_at) as newest_token,
    CASE 
        WHEN COUNT(*) > 0 THEN '✅ Tokens found'
        ELSE '❌ No tokens found'
    END as status
FROM user_device_tokens 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID;

-- Step 3: Check if the send_push_notification function exists
SELECT 
    'Step 3: Function Check' as debug_step,
    routine_name,
    routine_type,
    CASE 
        WHEN routine_name = 'send_push_notification' THEN '✅ Function exists'
        ELSE '❌ Function missing'
    END as status
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name = 'send_push_notification';

-- Step 4: Test the function directly
SELECT 
    'Step 4: Function Test' as debug_step,
    send_push_notification(
        '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
        '🔍 Debug Test',
        'Testing if the function works at all',
        'follow',
        jsonb_build_object('debug', true, 'step', 4, 'timestamp', NOW()::TEXT),
        1
    ) as function_result;

-- Step 5: Check edge function logs (manual check)
SELECT 
    'Step 5: Edge Function Logs' as debug_step,
    'Go to Supabase Dashboard → Edge Functions → send-push-notification → Logs' as instruction,
    'Look for recent calls and any error messages' as what_to_look_for;

-- Step 6: Check if notifications are being created
SELECT 
    'Step 6: Recent Notifications' as debug_step,
    COUNT(*) as total_notifications,
    COUNT(*) FILTER (WHERE created_at > NOW() - INTERVAL '1 hour') as last_hour,
    COUNT(*) FILTER (WHERE created_at > NOW() - INTERVAL '10 minutes') as last_10_minutes
FROM notifications 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID;

-- Step 7: Check app registration status
SELECT 
    'Step 7: App Status' as debug_step,
    'Make sure your app is:' as checklist,
    '1. Installed and running' as item1,
    '2. Has notification permissions granted' as item2,
    '3. Is registered for remote notifications' as item3,
    '4. Has a valid device token' as item4; 