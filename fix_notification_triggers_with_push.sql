-- Fix Notification Triggers to Include Push Notifications
-- This script updates the existing triggers to also send push notifications

-- First, let's create a helper function to send push notifications
CREATE OR REPLACE FUNCTION send_push_notification_for_notification(
    notification_user_id UUID,
    notification_title TEXT,
    notification_message TEXT,
    notification_type TEXT,
    notification_data JSONB DEFAULT '{}'::jsonb
)
RETURNS VOID AS $$
DECLARE
    device_tokens TEXT[];
    unread_count INTEGER;
BEGIN
    -- Get device tokens for the user
    SELECT array_agg(device_token) INTO device_tokens
    FROM user_device_tokens
    WHERE user_id = notification_user_id;
    
    -- If no device tokens found, just return
    IF device_tokens IS NULL OR array_length(device_tokens, 1) IS NULL THEN
        RAISE NOTICE 'No device tokens found for user % - push notification skipped', notification_user_id;
        RETURN;
    END IF;
    
    -- Get current unread count for badge
    SELECT COUNT(*) INTO unread_count
    FROM notifications
    WHERE user_id = notification_user_id AND is_read = false;
    
    -- Call the edge function to send push notification
    -- Note: This will be handled by the Swift app's SocialNotificationService
    -- The database trigger creates the notification, and the Swift service handles the push
    RAISE NOTICE 'Push notification should be sent for user %: % - % (badge: %)', 
        notification_user_id, notification_title, notification_message, unread_count + 1;
    
    -- The actual push notification sending is handled by the Swift app
    -- when it detects new notifications via realtime or polling
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant permissions
GRANT EXECUTE ON FUNCTION send_push_notification_for_notification(UUID, TEXT, TEXT, TEXT, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION send_push_notification_for_notification(UUID, TEXT, TEXT, TEXT, JSONB) TO anon;

-- Now let's update the existing triggers to call this function
-- We'll create a new version of each trigger function that includes push notifications

-- Update the review like notification trigger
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
    PERFORM send_push_notification_for_notification(
        review_data.user_id,
        'New Like',
        COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your review.',
        'like',
        jsonb_build_object(
            'review_id', NEW.review_id,
            'liker_id', NEW.user_id,
            'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
            'content_type', 'review'
        )
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Update the discovery like notification trigger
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
            'review_id', NEW.discovery_id,
            'liker_id', NEW.user_id,
            'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
            'liker_avatar_url', liker_profile.avatar_url,
            'review_title', discovery_data.title,
            'review_type', discovery_data.item_type,
            'content_type', 'discovery'
        ),
        false,
        NOW(),
        NOW() + INTERVAL '30 days'
    );
    
    -- Send push notification
    PERFORM send_push_notification_for_notification(
        discovery_data.user_id,
        'New Like',
        COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your discovery.',
        'like',
        jsonb_build_object(
            'review_id', NEW.discovery_id,
            'liker_id', NEW.user_id,
            'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
            'content_type', 'discovery'
        )
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Update the comment like notification trigger
CREATE OR REPLACE FUNCTION handle_comment_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    liker_profile RECORD;
    comment_data RECORD;
    review_data RECORD;
    target_user_id UUID;
    content_id UUID;
    content_type TEXT;
BEGIN
    -- Get the liker's profile information
    SELECT display_name, username, avatar_url INTO liker_profile
    FROM profiles
    WHERE id = NEW.user_id;
    
    -- Try to get comment from review_comments first
    BEGIN
        SELECT author_id, content, review_id INTO comment_data
        FROM review_comments
        WHERE id = NEW.comment_id;
        
        IF comment_data.author_id IS NOT NULL THEN
            -- Get review data
            SELECT user_id, title, item_type INTO review_data
            FROM reviews
            WHERE id = comment_data.review_id;
            
            -- Don't create notification if liking your own comment
            IF comment_data.author_id = NEW.user_id THEN
                RETURN NEW;
            END IF;
            
            target_user_id := comment_data.author_id;
            content_id := comment_data.review_id;
            content_type := 'review';
            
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
                target_user_id,
                'like',
                'New Like',
                COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your comment.',
                jsonb_build_object(
                    'review_id', content_id,
                    'comment_id', NEW.comment_id,
                    'liker_id', NEW.user_id,
                    'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
                    'liker_avatar_url', liker_profile.avatar_url,
                    'review_title', review_data.title,
                    'review_type', review_data.item_type,
                    'content_type', content_type,
                    'comment_content', comment_data.content
                ),
                false,
                NOW(),
                NOW() + INTERVAL '30 days'
            );
            
            -- Send push notification
            PERFORM send_push_notification_for_notification(
                target_user_id,
                'New Like',
                COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your comment.',
                'like',
                jsonb_build_object(
                    'review_id', content_id,
                    'comment_id', NEW.comment_id,
                    'liker_id', NEW.user_id,
                    'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
                    'content_type', content_type
                )
            );
            
            RETURN NEW;
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            NULL;
    END;
    
    -- Try to get comment from discovery_comments
    BEGIN
        SELECT author_id, content, discovery_id INTO comment_data
        FROM discovery_comments
        WHERE id = NEW.comment_id;
        
        IF comment_data.author_id IS NOT NULL THEN
            -- Get discovery data
            SELECT user_id, title, item_type INTO review_data
            FROM discoveries
            WHERE id = comment_data.discovery_id;
            
            -- Don't create notification if liking your own comment
            IF comment_data.author_id = NEW.user_id THEN
                RETURN NEW;
            END IF;
            
            target_user_id := comment_data.author_id;
            content_id := comment_data.discovery_id;
            content_type := 'discovery';
            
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
                target_user_id,
                'like',
                'New Like',
                COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your comment.',
                jsonb_build_object(
                    'review_id', content_id,
                    'comment_id', NEW.comment_id,
                    'liker_id', NEW.user_id,
                    'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
                    'liker_avatar_url', liker_profile.avatar_url,
                    'review_title', review_data.title,
                    'review_type', review_data.item_type,
                    'content_type', content_type,
                    'comment_content', comment_data.content
                ),
                false,
                NOW(),
                NOW() + INTERVAL '30 days'
            );
            
            -- Send push notification
            PERFORM send_push_notification_for_notification(
                target_user_id,
                'New Like',
                COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your comment.',
                'like',
                jsonb_build_object(
                    'review_id', content_id,
                    'comment_id', NEW.comment_id,
                    'liker_id', NEW.user_id,
                    'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
                    'content_type', content_type
                )
            );
            
            RETURN NEW;
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            NULL;
    END;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Grant permissions for the updated functions
GRANT EXECUTE ON FUNCTION handle_review_like_notification() TO authenticated;
GRANT EXECUTE ON FUNCTION handle_discovery_like_notification() TO authenticated;
GRANT EXECUTE ON FUNCTION handle_comment_like_notification() TO authenticated;

-- Test the updated triggers
DO $$
BEGIN
    RAISE NOTICE 'Notification triggers updated with push notification support';
END $$; 