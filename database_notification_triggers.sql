-- Database triggers for comprehensive notification system
-- This file contains all the triggers needed for notifications

-- 1. Repost Notification Trigger
CREATE OR REPLACE FUNCTION handle_repost_notification()
RETURNS TRIGGER AS $$
DECLARE
    content_owner_id UUID;
    reposter_profile RECORD;
    content_title TEXT;
    content_type TEXT;
BEGIN
    -- Get the reposter's profile information
    SELECT display_name, username, avatar_url INTO reposter_profile
    FROM profiles
    WHERE id = NEW.user_id;
    
    -- Determine content type and get content details
    content_type := NEW.content_type;
    
    -- Get content owner and title based on content type
    CASE NEW.content_type
        WHEN 'review' THEN
            SELECT user_id, title INTO content_owner_id, content_title
            FROM reviews
            WHERE id = NEW.content_id;
        WHEN 'discovery' THEN
            SELECT user_id, title INTO content_owner_id, content_title
            FROM discoveries
            WHERE id = NEW.content_id;
        WHEN 'comment' THEN
            -- For comments, we need to check both review_comments and discovery_comments
            BEGIN
                SELECT author_id, content INTO content_owner_id, content_title
                FROM review_comments
                WHERE id = NEW.content_id;
                
                IF content_owner_id IS NULL THEN
                    SELECT author_id, content INTO content_owner_id, content_title
                    FROM discovery_comments
                    WHERE id = NEW.content_id;
                END IF;
            END;
    END CASE;
    
    -- Don't create notification if reposter is the content owner
    IF content_owner_id = NEW.user_id THEN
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
        content_owner_id,
        'repost',
        'New Repost',
        COALESCE(reposter_profile.display_name, reposter_profile.username, 'Someone') || ' reposted your content.',
        jsonb_build_object(
            'reposter_id', NEW.user_id,
            'reposter_name', COALESCE(reposter_profile.display_name, reposter_profile.username, 'Someone'),
            'reposter_avatar_url', reposter_profile.avatar_url,
            'content_id', NEW.content_id,
            'content_type', NEW.content_type,
            'content_title', content_title
        ),
        false,
        NOW(),
        NOW() + INTERVAL '30 days'
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger for reposts
DROP TRIGGER IF EXISTS repost_notification_trigger ON reposts;
CREATE TRIGGER repost_notification_trigger
    AFTER INSERT ON reposts
    FOR EACH ROW
    EXECUTE FUNCTION handle_repost_notification();

-- 2. Follow Request Notification Trigger (using user_relationships table)
CREATE OR REPLACE FUNCTION handle_follow_notification()
RETURNS TRIGGER AS $$
DECLARE
    follower_profile RECORD;
    following_profile RECORD;
    notification_title TEXT;
    notification_message TEXT;
BEGIN
    -- Get the follower's profile information
    SELECT display_name, username, avatar_url INTO follower_profile
    FROM profiles
    WHERE id = NEW.follower_id;
    
    -- Get the following user's profile information to check if private
    SELECT privacy_settings->>'is_private_account' INTO following_profile
    FROM profiles
    WHERE id = NEW.following_id;
    
    -- Don't create notification if following yourself
    IF NEW.follower_id = NEW.following_id THEN
        RETURN NEW;
    END IF;
    
    -- Determine notification type based on account privacy and relationship status
    IF NEW.status = 'pending' THEN
        -- Follow request for private account
        notification_title := 'New Follow Request';
        notification_message := COALESCE(follower_profile.display_name, follower_profile.username, 'Someone') || ' requested to follow you.';
    ELSE
        -- Regular follow for public account
        notification_title := 'New Follower';
        notification_message := COALESCE(follower_profile.display_name, follower_profile.username, 'Someone') || ' started following you.';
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
        NEW.following_id,
        'follow',
        notification_title,
        notification_message,
        jsonb_build_object(
            'follower_id', NEW.follower_id,
            'follower_name', COALESCE(follower_profile.display_name, follower_profile.username, 'Someone'),
            'follower_avatar_url', follower_profile.avatar_url
        ),
        false,
        NOW(),
        NOW() + INTERVAL '30 days'
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger for follows (user_relationships table)
DROP TRIGGER IF EXISTS follow_notification_trigger ON user_relationships;
CREATE TRIGGER follow_notification_trigger
    AFTER INSERT ON user_relationships
    FOR EACH ROW
    EXECUTE FUNCTION handle_follow_notification();

-- 3. Enhanced Like Notification Trigger (for reviews)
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
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger for review likes
DROP TRIGGER IF EXISTS review_like_notification_trigger ON review_likes;
CREATE TRIGGER review_like_notification_trigger
    AFTER INSERT ON review_likes
    FOR EACH ROW
    EXECUTE FUNCTION handle_review_like_notification();

-- 4. Enhanced Discovery Like Notification Trigger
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
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger for discovery likes
DROP TRIGGER IF EXISTS discovery_like_notification_trigger ON discovery_likes;
CREATE TRIGGER discovery_like_notification_trigger
    AFTER INSERT ON discovery_likes
    FOR EACH ROW
    EXECUTE FUNCTION handle_discovery_like_notification();

-- 5. Enhanced Comment Like Notification Trigger
CREATE OR REPLACE FUNCTION handle_comment_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    liker_profile RECORD;
    comment_data RECORD;
    review_data RECORD;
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
                comment_data.author_id,
                'like',
                'New Like',
                COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your comment.',
                jsonb_build_object(
                    'review_id', comment_data.review_id,
                    'comment_id', NEW.comment_id,
                    'liker_id', NEW.user_id,
                    'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
                    'liker_avatar_url', liker_profile.avatar_url,
                    'review_title', review_data.title,
                    'review_type', review_data.item_type,
                    'content_type', 'review',
                    'comment_content', comment_data.content
                ),
                false,
                NOW(),
                NOW() + INTERVAL '30 days'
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
                comment_data.author_id,
                'like',
                'New Like',
                COALESCE(liker_profile.display_name, liker_profile.username, 'Someone') || ' liked your comment.',
                jsonb_build_object(
                    'review_id', comment_data.discovery_id,
                    'comment_id', NEW.comment_id,
                    'liker_id', NEW.user_id,
                    'liker_name', COALESCE(liker_profile.display_name, liker_profile.username, 'Someone'),
                    'liker_avatar_url', liker_profile.avatar_url,
                    'review_title', review_data.title,
                    'review_type', review_data.item_type,
                    'content_type', 'discovery',
                    'comment_content', comment_data.content
                ),
                false,
                NOW(),
                NOW() + INTERVAL '30 days'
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

-- Create the trigger for comment likes
DROP TRIGGER IF EXISTS comment_like_notification_trigger ON comment_likes;
CREATE TRIGGER comment_like_notification_trigger
    AFTER INSERT ON comment_likes
    FOR EACH ROW
    EXECUTE FUNCTION handle_comment_like_notification();

-- 6. Enhanced Review Comment Notification Trigger
CREATE OR REPLACE FUNCTION handle_review_comment_notification()
RETURNS TRIGGER AS $$
DECLARE
    commenter_profile RECORD;
    review_data RECORD;
    parent_comment_data RECORD;
BEGIN
    -- Get the commenter's profile information
    SELECT display_name, username, avatar_url INTO commenter_profile
    FROM profiles
    WHERE id = NEW.author_id;
    
    -- Get the review data
    SELECT user_id, title, item_type INTO review_data
    FROM reviews
    WHERE id = NEW.review_id;
    
    -- Check if this is a reply to a comment
    IF NEW.parent_id IS NOT NULL THEN
        -- Get parent comment data
        SELECT author_id, content INTO parent_comment_data
        FROM review_comments
        WHERE id = NEW.parent_id;
        
        -- Don't create notification if replying to your own comment
        IF parent_comment_data.author_id = NEW.author_id THEN
            RETURN NEW;
        END IF;
        
        -- Create notification for parent comment author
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
            parent_comment_data.author_id,
            'comment',
            'New Reply',
            COALESCE(commenter_profile.display_name, commenter_profile.username, 'Someone') || ' replied to your comment.',
            jsonb_build_object(
                'review_id', NEW.review_id,
                'comment_id', NEW.id,
                'commenter_id', NEW.author_id,
                'commenter_name', COALESCE(commenter_profile.display_name, commenter_profile.username, 'Someone'),
                'commenter_avatar_url', commenter_profile.avatar_url,
                'review_title', review_data.title,
                'review_type', review_data.item_type,
                'content_type', 'review',
                'comment_content', NEW.content
            ),
            false,
            NOW(),
            NOW() + INTERVAL '30 days'
        );
    ELSE
        -- This is a direct comment on the review
        -- Don't create notification if commenting on your own review
        IF review_data.user_id = NEW.author_id THEN
            RETURN NEW;
        END IF;
        
        -- Create notification for review author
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
            'comment',
            'New Comment',
            COALESCE(commenter_profile.display_name, commenter_profile.username, 'Someone') || ' commented on your review.',
            jsonb_build_object(
                'review_id', NEW.review_id,
                'comment_id', NEW.id,
                'commenter_id', NEW.author_id,
                'commenter_name', COALESCE(commenter_profile.display_name, commenter_profile.username, 'Someone'),
                'commenter_avatar_url', commenter_profile.avatar_url,
                'review_title', review_data.title,
                'review_type', review_data.item_type,
                'content_type', 'review',
                'comment_content', NEW.content
            ),
            false,
            NOW(),
            NOW() + INTERVAL '30 days'
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger for review comments
DROP TRIGGER IF EXISTS review_comment_notification_trigger ON review_comments;
CREATE TRIGGER review_comment_notification_trigger
    AFTER INSERT ON review_comments
    FOR EACH ROW
    EXECUTE FUNCTION handle_review_comment_notification();

-- 7. Enhanced Discovery Comment Notification Trigger
CREATE OR REPLACE FUNCTION handle_discovery_comment_notification()
RETURNS TRIGGER AS $$
DECLARE
    commenter_profile RECORD;
    discovery_data RECORD;
    parent_comment_data RECORD;
BEGIN
    -- Get the commenter's profile information
    SELECT display_name, username, avatar_url INTO commenter_profile
    FROM profiles
    WHERE id = NEW.author_id;
    
    -- Get the discovery data
    SELECT user_id, title, item_type INTO discovery_data
    FROM discoveries
    WHERE id = NEW.discovery_id;
    
    -- Check if this is a reply to a comment
    IF NEW.parent_id IS NOT NULL THEN
        -- Get parent comment data
        SELECT author_id, content INTO parent_comment_data
        FROM discovery_comments
        WHERE id = NEW.parent_id;
        
        -- Don't create notification if replying to your own comment
        IF parent_comment_data.author_id = NEW.author_id THEN
            RETURN NEW;
        END IF;
        
        -- Create notification for parent comment author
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
            parent_comment_data.author_id,
            'comment',
            'New Reply',
            COALESCE(commenter_profile.display_name, commenter_profile.username, 'Someone') || ' replied to your comment.',
            jsonb_build_object(
                'review_id', NEW.discovery_id,
                'comment_id', NEW.id,
                'commenter_id', NEW.author_id,
                'commenter_name', COALESCE(commenter_profile.display_name, commenter_profile.username, 'Someone'),
                'commenter_avatar_url', commenter_profile.avatar_url,
                'review_title', discovery_data.title,
                'review_type', discovery_data.item_type,
                'content_type', 'discovery',
                'comment_content', NEW.content
            ),
            false,
            NOW(),
            NOW() + INTERVAL '30 days'
        );
    ELSE
        -- This is a direct comment on the discovery
        -- Don't create notification if commenting on your own discovery
        IF discovery_data.user_id = NEW.author_id THEN
            RETURN NEW;
        END IF;
        
        -- Create notification for discovery author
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
            'comment',
            'New Comment',
            COALESCE(commenter_profile.display_name, commenter_profile.username, 'Someone') || ' commented on your discovery.',
            jsonb_build_object(
                'review_id', NEW.discovery_id,
                'comment_id', NEW.id,
                'commenter_id', NEW.author_id,
                'commenter_name', COALESCE(commenter_profile.display_name, commenter_profile.username, 'Someone'),
                'commenter_avatar_url', commenter_profile.avatar_url,
                'review_title', discovery_data.title,
                'review_type', discovery_data.item_type,
                'content_type', 'discovery',
                'comment_content', NEW.content
            ),
            false,
            NOW(),
            NOW() + INTERVAL '30 days'
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger for discovery comments
DROP TRIGGER IF EXISTS discovery_comment_notification_trigger ON discovery_comments;
CREATE TRIGGER discovery_comment_notification_trigger
    AFTER INSERT ON discovery_comments
    FOR EACH ROW
    EXECUTE FUNCTION handle_discovery_comment_notification();

-- Grant necessary permissions
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO anon;

-- Enable RLS on notifications table if not already enabled
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- Create RLS policies for notifications
DROP POLICY IF EXISTS "Users can view their own notifications" ON notifications;
CREATE POLICY "Users can view their own notifications" ON notifications
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own notifications" ON notifications;
CREATE POLICY "Users can update their own notifications" ON notifications
    FOR UPDATE USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own notifications" ON notifications;
CREATE POLICY "Users can delete their own notifications" ON notifications
    FOR DELETE USING (auth.uid() = user_id);

-- Allow system to insert notifications (for triggers)
DROP POLICY IF EXISTS "System can insert notifications" ON notifications;
CREATE POLICY "System can insert notifications" ON notifications
    FOR INSERT WITH CHECK (true);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON notifications(user_id);
CREATE INDEX IF NOT EXISTS idx_notifications_type ON notifications(type);
CREATE INDEX IF NOT EXISTS idx_notifications_created_at ON notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_is_read ON notifications(is_read);

-- Create function to cleanup old notifications
DROP FUNCTION IF EXISTS cleanup_expired_notifications();
CREATE OR REPLACE FUNCTION cleanup_expired_notifications()
RETURNS void AS $$
BEGIN
    DELETE FROM notifications 
    WHERE expires_at < NOW() 
    AND created_at < NOW() - INTERVAL '90 days';
END;
$$ LANGUAGE plpgsql;

-- Create a scheduled job to cleanup old notifications (runs daily)
-- Note: This requires the pg_cron extension to be enabled
-- SELECT cron.schedule(
--     'cleanup-notifications',
--     '0 2 * * *', -- Daily at 2 AM
--     'SELECT cleanup_expired_notifications();'
-- ); 