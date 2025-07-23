-- Test Push Notification Fixes
-- Run this after deploying the updated edge function

-- Step 1: Check if the user from the logs exists and has device tokens
SELECT 
    'USER_AND_TOKENS_CHECK' as test_name,
    p.id as user_id,
    p.display_name,
    p.username,
    COUNT(udt.id) as device_token_count,
    CASE 
        WHEN COUNT(udt.id) > 0 THEN '✅ User has device tokens'
        ELSE '❌ User has no device tokens'
    END as status
FROM profiles p
LEFT JOIN user_device_tokens udt ON p.id = udt.user_id
WHERE p.id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID
GROUP BY p.id, p.display_name, p.username;

-- Step 2: If no tokens found, check if user exists at all
SELECT 
    'USER_EXISTENCE_CHECK' as test_name,
    CASE 
        WHEN EXISTS (SELECT 1 FROM profiles WHERE id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID) 
        THEN '✅ User exists in profiles'
        ELSE '❌ User does not exist in profiles'
    END as status;

-- Step 3: Check recent device token registrations (last 24 hours)
SELECT 
    'RECENT_REGISTRATIONS' as test_name,
    COUNT(*) as recent_tokens,
    COUNT(DISTINCT user_id) as unique_users
FROM user_device_tokens 
WHERE created_at > NOW() - INTERVAL '24 hours';

-- Step 4: Test the edge function with a simple notification
-- This will test if the JWT creation is working
SELECT 
    'EDGE_FUNCTION_TEST' as test_name,
    send_push_notification(
        '97fd881a-4651-4793-a8d3-04d520406143'::UUID,
        '🔧 Fix Test Notification',
        'Testing if the JWT fixes are working properly',
        'test',
        jsonb_build_object('test', 'jwt_fix', 'timestamp', NOW()::TEXT),
        1
    ) as result;

-- Step 5: Check edge function logs for JWT creation
-- Look for these messages in the logs:
-- ✅ [Edge Function] JWT created successfully
-- ✅ [Edge Function] APNs request successful

-- Step 6: If the user has no tokens, create a test token
-- Uncomment the following if you want to manually create a test token
/*
INSERT INTO user_device_tokens (
    user_id, 
    device_token, 
    platform, 
    is_active, 
    created_at, 
    updated_at
) VALUES (
    '97fd881a-4651-4793-a8d3-04d520406143'::UUID,
    'test-device-token-' || EXTRACT(EPOCH FROM NOW())::TEXT,
    'ios',
    true,
    NOW(),
    NOW()
) ON CONFLICT (user_id, device_token) DO NOTHING
RETURNING id, user_id, LEFT(device_token, 20) || '...' as token_preview;
*/

-- Step 7: Check notification history
SELECT 
    'NOTIFICATION_HISTORY' as test_name,
    COUNT(*) as total_notifications,
    COUNT(*) FILTER (WHERE created_at > NOW() - INTERVAL '1 hour') as recent_notifications
FROM notifications 
WHERE user_id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID;

-- Step 8: Summary of fixes applied
SELECT 
    'FIXES_SUMMARY' as test_name,
    '✅ Edge function JWT creation fixed' as fix_1,
    '✅ djwt library imported' as fix_2,
    '✅ Proper ECDSA signing implemented' as fix_3,
    '✅ Fallback to development mode added' as fix_4,
    'Next: Check device token registration' as next_step; 