-- Fix Missing Notification Triggers
-- This will set up the notification triggers that are missing

-- 1. Create the discovery like notification function
CREATE OR REPLACE FUNCTION handle_discovery_like_notification()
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
    
    -- Create notification data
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
    
    -- Send push notification
    PERFORM send_push_notification(
        discovery_data.user_id,
        'New Like',
        COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your discovery.',
        'like',
        jsonb_build_object(
            'discovery_id', NEW.discovery_id,
            'liker_id', NEW.user_id,
            'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
            'content_type', 'discovery'
        ),
        1
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 2. Create the discovery like notification trigger
DROP TRIGGER IF EXISTS discovery_like_notification_trigger ON discovery_likes;
CREATE TRIGGER discovery_like_notification_trigger
    AFTER INSERT ON discovery_likes
    FOR EACH ROW
    EXECUTE FUNCTION handle_discovery_like_notification();

-- 3. Create the review like notification function
CREATE OR REPLACE FUNCTION handle_review_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    liker_profile RECORD;
    review_data RECORD;
BEGIN
    -- Get the liker's profile information
    SELECT display_name, username, avatar_url INTO liker_profile
    FROM profiles
    WHERE id = NEW.user_id;
    
    -- Get the review data
    SELECT user_id, title, item_type INTO review_data
    FROM reviews
    WHERE id = NEW.review_id;
    
    -- Don't create notification if liking your own review
    IF review_data.user_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Create notification data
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
        review_data.user_id,
        'like',
        'New Like',
        COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your review.',
        jsonb_build_object(
            'review_id', NEW.review_id,
            'liker_id', NEW.user_id,
            'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
            'liker_avatar_url', liker_profile.avatar_url,
            'review_title', review_data.title,
            'review_type', review_data.item_type,
            'content_type', 'review'
        ),
        false,
        NOW(),
        NOW() + INTERVAL '30 days'
    );
    
    -- Send push notification
    PERFORM send_push_notification(
        review_data.user_id,
        'New Like',
        COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your review.',
        'like',
        jsonb_build_object(
            'review_id', NEW.review_id,
            'liker_id', NEW.user_id,
            'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
            'content_type', 'review'
        ),
        1
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 4. Create the review like notification trigger
DROP TRIGGER IF EXISTS review_like_notification_trigger ON review_likes;
CREATE TRIGGER review_like_notification_trigger
    AFTER INSERT ON review_likes
    FOR EACH ROW
    EXECUTE FUNCTION handle_review_like_notification();

-- 5. Grant permissions
GRANT EXECUTE ON FUNCTION handle_discovery_like_notification() TO authenticated;
GRANT EXECUTE ON FUNCTION handle_review_like_notification() TO authenticated;

-- 6. Test the triggers
DO $$
BEGIN
    RAISE NOTICE 'Notification triggers created successfully!';
END $$; 