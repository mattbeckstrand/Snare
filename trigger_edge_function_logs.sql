-- Trigger Edge Function to Generate Logs
-- This will help us see if the JWT fixes are working

-- Test 1: Simple notification for Matt (who has tokens)
SELECT 
    'TRIGGER_TEST_1' as test_name,
    send_push_notification(
        '97fd881a-4651-4793-a8d3-04d520406143'::UUID,
        '🔔 Log Test Notification',
        'Testing edge function logs - Matt should receive this!',
        'test',
        jsonb_build_object('test', 'log_test', 'timestamp', NOW()::TEXT),
        1
    ) as result;

-- Test 2: Another notification to ensure logs are generated
SELECT 
    'TRIGGER_TEST_2' as test_name,
    send_push_notification(
        '97fd881a-4651-4793-a8d3-04d520406143'::UUID,
        '🎯 Second Test Notification',
        'This should also generate edge function logs',
        'test',
        jsonb_build_object('test', 'second_log_test', 'timestamp', NOW()::TEXT),
        2
    ) as result;

-- Test 3: Test for Danny (who has no tokens) - this should show "no tokens found"
SELECT 
    'TRIGGER_TEST_3' as test_name,
    send_push_notification(
        '467F6FB9-0B2B-428B-ABD7-0FDB436E1988'::UUID,
        '❌ No Token Test',
        'This should fail because Danny has no device tokens',
        'test',
        jsonb_build_object('test', 'no_token_test', 'timestamp', NOW()::TEXT),
        1
    ) as result; 