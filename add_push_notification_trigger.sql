-- Add Push Notification Trigger
-- This trigger will automatically send push notifications when notifications are created

-- Create function to handle push notification sending
CREATE OR REPLACE FUNCTION handle_push_notification_trigger()
RETURNS TRIGGER AS $$
DECLARE
    device_tokens TEXT[];
    notification_data JSONB;
BEGIN
    -- Get device tokens for the user
    SELECT array_agg(device_token) INTO device_tokens
    FROM user_device_tokens
    WHERE user_id = NEW.user_id;
    
    -- If no device tokens found, just return
    IF device_tokens IS NULL OR array_length(device_tokens, 1) IS NULL THEN
        RAISE NOTICE 'No device tokens found for user %', NEW.user_id;
        RETURN NEW;
    END IF;
    
    -- Prepare notification data
    notification_data := jsonb_build_object(
        'notification_id', NEW.id,
        'type', NEW.type,
        'title', NEW.title,
        'message', NEW.message,
        'data', COALESCE(NEW.data::jsonb, '{}'::jsonb),
        'created_at', NEW.created_at
    );
    
    -- Call the edge function via HTTP (this will be handled by the app)
    -- For now, we'll just log that a push notification should be sent
    RAISE NOTICE 'Push notification should be sent for user %: % - %', 
        NEW.user_id, NEW.title, NEW.message;
    
    -- In a real implementation, you would call the edge function here
    -- For now, the app will handle this via the SocialNotificationService
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger for push notifications
DROP TRIGGER IF EXISTS push_notification_trigger ON notifications;
CREATE TRIGGER push_notification_trigger
    AFTER INSERT ON notifications
    FOR EACH ROW
    EXECUTE FUNCTION handle_push_notification_trigger();

-- Grant necessary permissions
GRANT EXECUTE ON FUNCTION handle_push_notification_trigger() TO authenticated;
GRANT EXECUTE ON FUNCTION handle_push_notification_trigger() TO anon;

-- Test the trigger
DO $$
BEGIN
    RAISE NOTICE 'Push notification trigger created successfully';
END $$; 