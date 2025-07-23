-- Check APNs Configuration
-- This will help us identify what's wrong with the APNs setup

-- Step 1: Test the current APNs configuration
SELECT 
    'APNs Configuration Test' as test_name,
    send_push_notification(
        '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
        '🔧 APNs Config Test',
        'Testing APNs configuration details',
        'follow',
        jsonb_build_object('test', true, 'apns_check', true),
        1
    ) as result;

-- Step 2: Check what mode the function is running in
SELECT 
    'Function Mode Check' as check_name,
    CASE 
        WHEN send_push_notification(
            '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
            'Mode Test',
            'Testing function mode',
            'follow',
            jsonb_build_object('mode_test', true),
            1
        )->>'mode' = 'development' THEN '❌ Development Mode - APNs variables missing or invalid'
        WHEN send_push_notification(
            '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
            'Mode Test',
            'Testing function mode',
            'follow',
            jsonb_build_object('mode_test', true),
            1
        )->>'mode' = 'apns' THEN '✅ Production Mode - APNs configured correctly'
        ELSE '❓ Unknown Mode - Check edge function logs'
    END as function_mode; 