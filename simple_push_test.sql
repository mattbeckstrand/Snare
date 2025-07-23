-- Simple Push Notification Test
-- This tests the connection between database and push notifications

-- Step 1: Create the push notification trigger (if it doesn't exist)
CREATE OR REPLACE FUNCTION send_push_for_notification()
RETURNS TRIGGER AS $$
BEGIN
    -- Send push notification via the edge function
    PERFORM send_push_notification(
        NEW.user_id,
        NEW.title,
        NEW.message,
        NEW.type,
        NEW.data,
        1  -- Badge count
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Step 2: Create trigger (drop if exists first)
DROP TRIGGER IF EXISTS notification_push_trigger ON notifications;
CREATE TRIGGER notification_push_trigger
    AFTER INSERT ON notifications
    FOR EACH ROW
    EXECUTE FUNCTION send_push_for_notification();

-- Step 3: Grant permissions
GRANT EXECUTE ON FUNCTION send_push_for_notification() TO authenticated;

-- Step 4: Test with a valid notification type
DO $$
DECLARE
    test_user_id UUID;
BEGIN
    -- Get a user with device tokens for testing
    SELECT user_id INTO test_user_id
    FROM user_device_tokens 
    ORDER BY updated_at DESC
    LIMIT 1;
    
    IF test_user_id IS NOT NULL THEN
        RAISE NOTICE 'Testing push notification for user: %', test_user_id;
        
        -- Insert a test notification with valid type
        INSERT INTO notifications (
            user_id,
            type,
            title,
            message,
            data,
            is_read
        ) VALUES (
            test_user_id,
            'follow',  -- Valid type from constraint
            '🔔 Push Test',
            'Testing push notification delivery',
            jsonb_build_object('test', true, 'timestamp', NOW()::TEXT),
            false
        );
        
        RAISE NOTICE '✅ Test notification inserted successfully';
    ELSE
        RAISE NOTICE '❌ No users with device tokens found';
    END IF;
END $$;

-- Step 5: Verify the trigger was created
SELECT 
    'Trigger Status' as test_name,
    CASE 
        WHEN EXISTS (
            SELECT 1 FROM information_schema.triggers 
            WHERE trigger_name = 'notification_push_trigger'
        ) THEN '✅ Trigger created successfully'
        ELSE '❌ Trigger not created'
    END as status; 