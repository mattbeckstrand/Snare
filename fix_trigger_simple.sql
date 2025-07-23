-- Fix Trigger Simple Version
-- This creates a simpler trigger that just creates notifications

-- 1. Create a simpler discovery like notification function (without push notification)
CREATE OR REPLACE FUNCTION handle_discovery_like_notification_simple()
RETURNS TRIGGER AS $$
DECLARE
    liker_profile RECORD;
    discovery_data RECORD;
BEGIN
    -- Get the liker's profile information
    SELECT display_name, username, avatar_url INTO liker_profile
    FROM profiles
    WHERE id = NEW.user_id;
    
    -- Get the discovery data
    SELECT user_id, title, item_type INTO discovery_data
    FROM discoveries
    WHERE id = NEW.discovery_id;
    
    -- Don't create notification if liking your own discovery
    IF discovery_data.user_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Create notification data (without push notification for now)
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
        discovery_data.user_id,
        'like',
        'New Like',
        COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your discovery.',
        jsonb_build_object(
            'discovery_id', NEW.discovery_id,
            'liker_id', NEW.user_id,
            'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
            'liker_avatar_url', liker_profile.avatar_url,
            'discovery_title', discovery_data.title,
            'discovery_type', discovery_data.item_type,
            'content_type', 'discovery'
        ),
        false,
        NOW(),
        NOW() + INTERVAL '30 days'
    );
    
    -- Log that we created a notification
    RAISE NOTICE 'Created notification for user % when user % liked discovery %', 
        discovery_data.user_id, NEW.user_id, NEW.discovery_id;
    
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    -- Log any errors
    RAISE NOTICE 'Error in handle_discovery_like_notification_simple: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 2. Create the trigger with the simple function
DROP TRIGGER IF EXISTS discovery_like_notification_trigger ON discovery_likes;
CREATE TRIGGER discovery_like_notification_trigger
    AFTER INSERT ON discovery_likes
    FOR EACH ROW
    EXECUTE FUNCTION handle_discovery_like_notification_simple();

-- 3. Grant permissions
GRANT EXECUTE ON FUNCTION handle_discovery_like_notification_simple() TO authenticated;

-- 4. Test the trigger by manually inserting a like
-- (This will test if the simple trigger works)
INSERT INTO discovery_likes (user_id, discovery_id) 
VALUES ('8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID, '109b9552-e01c-4003-8dc1-8318dc1764d6'::UUID);

-- 5. Check if notification was created
SELECT 
    'Test Result' as check_type,
    id,
    user_id,
    type,
    title,
    message,
    created_at
FROM notifications 
WHERE created_at > NOW() - INTERVAL '2 minutes'
ORDER BY created_at DESC; 