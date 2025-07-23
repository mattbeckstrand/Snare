-- Fix Database to Push Notification Connection
-- This script connects the database triggers to the push notification system

-- Step 1: Create a function to send push notification when a notification is created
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
        1  -- Badge count will be calculated by the edge function
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Step 2: Create trigger to send push notification when notification is inserted
DROP TRIGGER IF EXISTS notification_push_trigger ON notifications;
CREATE TRIGGER notification_push_trigger
    AFTER INSERT ON notifications
    FOR EACH ROW
    EXECUTE FUNCTION send_push_for_notification();

-- Step 3: Grant permissions
GRANT EXECUTE ON FUNCTION send_push_for_notification() TO authenticated;

-- Step 4: Test the connection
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
        -- Insert a test notification (this should trigger the push)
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
            'like',
            '🔧 Database Connection Test',
            'Testing if database triggers now send push notifications',
            jsonb_build_object('test', true, 'database_trigger', true, 'timestamp', NOW()::TEXT),
            false,
            NOW(),
            NOW() + INTERVAL '30 days'
        );
        
        RAISE NOTICE 'Test notification inserted for user % - check if push notification was sent', test_user_id;
    ELSE
        RAISE NOTICE 'No users with device tokens found for testing';
    END IF;
END $$;

-- Step 5: Verify the trigger was created
SELECT 
    trigger_name,
    event_manipulation,
    event_object_table
FROM information_schema.triggers 
WHERE trigger_schema = 'public'
AND trigger_name = 'notification_push_trigger'; 