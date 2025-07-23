-- Final Push Notification Debug
-- This will help us find why notifications aren't reaching phones

-- 1. Check if the edge function is actually being called
SELECT 'EDGE FUNCTION CALL ANALYSIS' as check_type;
-- Note: You need to check this manually in Supabase Dashboard:
-- Go to: Edge Functions > send-push-notification > Logs
-- Look for recent invocations and any error messages

-- 2. Check device tokens for Matt specifically
SELECT 'MATT BECKSTRAND DEVICE TOKENS' as check_type;
SELECT 
    udt.user_id,
    p.display_name,
    p.username,
    udt.device_token,
    udt.created_at,
    udt.updated_at
FROM user_device_tokens udt
JOIN profiles p ON udt.user_id = p.id
WHERE p.display_name = 'Matt Beckstrand'
ORDER BY udt.created_at DESC;

-- 3. Check Matt's recent notifications
SELECT 'MATT BECKSTRAND RECENT NOTIFICATIONS' as check_type;
SELECT 
    n.id,
    n.type,
    n.title,
    n.message,
    n.created_at,
    n.data
FROM notifications n
JOIN profiles p ON n.user_id = p.id
WHERE p.display_name = 'Matt Beckstrand'
AND n.created_at > NOW() - INTERVAL '1 hour'
ORDER BY n.created_at DESC
LIMIT 10;

-- 4. Check if there are any failed notification attempts
SELECT 'FAILED NOTIFICATION ATTEMPTS' as check_type;
SELECT 
    COUNT(*) as total_notifications,
    COUNT(CASE WHEN data->>'error' IS NOT NULL THEN 1 END) as failed_notifications,
    COUNT(CASE WHEN data->>'sent' = 'false' THEN 1 END) as unsent_notifications,
    COUNT(CASE WHEN data->>'edge_function_called' = 'true' THEN 1 END) as edge_function_calls
FROM notifications 
WHERE created_at > NOW() - INTERVAL '1 hour';

-- 5. Test edge function directly with Matt's user ID
SELECT 'DIRECT EDGE FUNCTION TEST FOR MATT' as check_type;
-- Get Matt's user ID for direct testing
SELECT 
    p.id as matt_user_id,
    p.display_name,
    COUNT(udt.device_token) as device_token_count
FROM profiles p
LEFT JOIN user_device_tokens udt ON p.id = udt.user_id
WHERE p.display_name = 'Matt Beckstrand'
GROUP BY p.id, p.display_name;

-- 6. Check notification settings for Matt
SELECT 'MATT BECKSTRAND NOTIFICATION SETTINGS' as check_type;
SELECT 
    p.id,
    p.display_name,
    p.username,
    p.notification_settings
FROM profiles p
WHERE p.display_name = 'Matt Beckstrand';

-- 7. Check if there are any APNs-related errors in notifications
SELECT 'APNS ERROR ANALYSIS' as check_type;
SELECT 
    n.id,
    n.type,
    n.title,
    n.created_at,
    n.data
FROM notifications n
WHERE n.data::text LIKE '%error%'
OR n.data::text LIKE '%APNS%'
OR n.data::text LIKE '%failed%'
AND n.created_at > NOW() - INTERVAL '1 hour'
ORDER BY n.created_at DESC
LIMIT 10;

-- 8. Create a test notification for Matt to trigger edge function
SELECT 'CREATE TEST NOTIFICATION FOR MATT' as check_type;
DO $$
DECLARE
    matt_user_id UUID;
    test_notification_id UUID;
BEGIN
    -- Get Matt's user ID
    SELECT p.id INTO matt_user_id
    FROM profiles p
    WHERE p.display_name = 'Matt Beckstrand'
    LIMIT 1;
    
    IF matt_user_id IS NULL THEN
        RAISE NOTICE '❌ Matt Beckstrand not found in profiles';
        RETURN;
    END IF;
    
    RAISE NOTICE '✅ Found Matt Beckstrand with user ID: %', matt_user_id;
    
    -- Check if Matt has device tokens
    IF EXISTS (SELECT 1 FROM user_device_tokens WHERE user_id = matt_user_id) THEN
        RAISE NOTICE '✅ Matt has device tokens - push notification should work';
    ELSE
        RAISE NOTICE '❌ Matt has no device tokens - this is the problem!';
        RETURN;
    END IF;
    
    -- Create a test notification
    INSERT INTO notifications (
        user_id,
        type,
        title,
        message,
        data,
        is_read,
        created_at,
        expires_at
    ) VALUES (
        matt_user_id,
        'test',
        'Direct Test Notification',
        'Testing if edge function is called for Matt',
        '{"test": true, "direct_test": true, "timestamp": "' || NOW() || '"}'::jsonb,
        false,
        NOW(),
        NOW() + INTERVAL '30 days'
    ) RETURNING id INTO test_notification_id;
    
    RAISE NOTICE '✅ Test notification created for Matt with ID: %', test_notification_id;
    RAISE NOTICE '🔍 Check Supabase Edge Function logs for this notification ID: %', test_notification_id;
    RAISE NOTICE '🔍 Look for logs with user ID: %', matt_user_id;
    
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '❌ Failed to create test notification: %', SQLERRM;
END $$; 