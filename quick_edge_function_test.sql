-- Quick Edge Function Test
-- This will help us see if the edge function is being called

-- 1. Check recent notifications and their data
SELECT 'RECENT NOTIFICATIONS ANALYSIS' as check_type;
SELECT 
    n.type,
    n.title,
    n.message,
    n.created_at,
    n.data,
    p.display_name as recipient_name
FROM notifications n
JOIN profiles p ON n.user_id = p.id
WHERE n.created_at > NOW() - INTERVAL '2 hours'
ORDER BY n.created_at DESC
LIMIT 10;

-- 2. Check if users have device tokens
SELECT 'DEVICE TOKEN STATUS' as check_type;
SELECT 
    p.display_name,
    p.username,
    COUNT(udt.device_token) as token_count,
    MAX(udt.created_at) as last_token_created
FROM profiles p
LEFT JOIN user_device_tokens udt ON p.id = udt.user_id
GROUP BY p.id, p.display_name, p.username
ORDER BY token_count DESC;

-- 3. Check notification types distribution
SELECT 'NOTIFICATION TYPES' as check_type;
SELECT 
    type,
    COUNT(*) as count,
    COUNT(CASE WHEN created_at > NOW() - INTERVAL '1 hour' THEN 1 END) as last_hour
FROM notifications 
WHERE created_at > NOW() - INTERVAL '24 hours'
GROUP BY type
ORDER BY count DESC;

-- 4. Test edge function call manually
SELECT 'MANUAL EDGE FUNCTION TEST' as check_type;
-- This will create a test notification that should trigger the edge function
DO $$
DECLARE
    test_user_id UUID;
    test_notification_id UUID;
BEGIN
    -- Get a user who has device tokens
    SELECT udt.user_id INTO test_user_id
    FROM user_device_tokens udt
    LIMIT 1;
    
    IF test_user_id IS NULL THEN
        RAISE NOTICE '❌ No users with device tokens found';
        RETURN;
    END IF;
    
    RAISE NOTICE '✅ Testing with user ID: %', test_user_id;
    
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
        test_user_id,
        'test',
        'Edge Function Test',
        'Testing if edge function is being called',
        '{"test": true, "edge_function_test": true, "timestamp": "' || NOW() || '"}'::jsonb,
        false,
        NOW(),
        NOW() + INTERVAL '30 days'
    ) RETURNING id INTO test_notification_id;
    
    RAISE NOTICE '✅ Test notification created with ID: %', test_notification_id;
    RAISE NOTICE '🔍 Check Supabase Edge Function logs for: send-push-notification';
    RAISE NOTICE '🔍 Look for logs with this notification ID: %', test_notification_id;
    
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '❌ Failed to create test notification: %', SQLERRM;
END $$; 