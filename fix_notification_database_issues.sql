-- Comprehensive Notification Database Fix
-- This script fixes all notification-related database issues

-- 1. First, ensure the notifications table exists with correct structure
CREATE TABLE IF NOT EXISTS public.notifications (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    type TEXT NOT NULL CHECK (type IN ('like', 'comment', 'follow', 'repost', 'message', 'mention', 'listening_activity')),
    title TEXT NOT NULL,
    message TEXT NOT NULL,
    data JSONB DEFAULT '{}'::jsonb,
    is_read BOOLEAN DEFAULT false,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    expires_at TIMESTAMP WITH TIME ZONE DEFAULT (NOW() + INTERVAL '30 days')
);

-- Enable RLS on notifications
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- Create RLS policies for notifications
DROP POLICY IF EXISTS "Users can view their own notifications" ON notifications;
CREATE POLICY "Users can view their own notifications" ON notifications
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own notifications" ON notifications;
CREATE POLICY "Users can update their own notifications" ON notifications
    FOR UPDATE USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "System can insert notifications" ON notifications;
CREATE POLICY "System can insert notifications" ON notifications
    FOR INSERT WITH CHECK (true);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON notifications(user_id);
CREATE INDEX IF NOT EXISTS idx_notifications_type ON notifications(type);
CREATE INDEX IF NOT EXISTS idx_notifications_created_at ON notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_is_read ON notifications(is_read);

-- 2. Fix the repost notification trigger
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

-- 3. Fix the review like notification trigger
CREATE OR REPLACE FUNCTION handle_review_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    review_data RECORD;
    liker_profile RECORD;
BEGIN
    -- Get the review data
    SELECT user_id, title, item_type INTO review_data
    FROM reviews
    WHERE id = NEW.review_id;
    
    -- Get the liker's profile information
    SELECT display_name, username, avatar_url INTO liker_profile
    FROM profiles
    WHERE id = NEW.user_id;
    
    -- Don't create notification if user is liking their own review
    IF review_data.user_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Create notification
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

-- 4. Fix the discovery like notification trigger
CREATE OR REPLACE FUNCTION handle_discovery_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    discovery_data RECORD;
    liker_profile RECORD;
BEGIN
    -- Get the discovery data
    SELECT user_id, title, item_type INTO discovery_data
    FROM discoveries
    WHERE id = NEW.discovery_id;
    
    -- Get the liker's profile information
    SELECT display_name, username, avatar_url INTO liker_profile
    FROM profiles
    WHERE id = NEW.user_id;
    
    -- Don't create notification if user is liking their own discovery
    IF discovery_data.user_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Create notification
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

-- 5. Fix the review comment notification trigger
CREATE OR REPLACE FUNCTION handle_review_comment_notification()
RETURNS TRIGGER AS $$
DECLARE
    review_data RECORD;
    commenter_profile RECORD;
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

-- 6. Fix the discovery comment notification trigger
CREATE OR REPLACE FUNCTION handle_discovery_comment_notification()
RETURNS TRIGGER AS $$
DECLARE
    discovery_data RECORD;
    commenter_profile RECORD;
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

-- 7. Create function to cleanup expired notifications
CREATE OR REPLACE FUNCTION cleanup_expired_notifications()
RETURNS void AS $$
BEGIN
    DELETE FROM notifications 
    WHERE expires_at < NOW();
END;
$$ LANGUAGE plpgsql;

-- 8. Grant necessary permissions
GRANT EXECUTE ON FUNCTION handle_repost_notification() TO authenticated;
GRANT EXECUTE ON FUNCTION handle_review_like_notification() TO authenticated;
GRANT EXECUTE ON FUNCTION handle_discovery_like_notification() TO authenticated;
GRANT EXECUTE ON FUNCTION handle_review_comment_notification() TO authenticated;
GRANT EXECUTE ON FUNCTION handle_discovery_comment_notification() TO authenticated;
GRANT EXECUTE ON FUNCTION cleanup_expired_notifications() TO authenticated;

-- 9. Verify the fixes
DO $$
BEGIN
    -- Check if notifications table exists
    IF NOT EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'notifications') THEN
        RAISE EXCEPTION 'Notifications table does not exist';
    END IF;
    
    -- Check if triggers exist
    IF NOT EXISTS (SELECT FROM pg_trigger WHERE tgname = 'repost_notification_trigger') THEN
        RAISE EXCEPTION 'Repost notification trigger does not exist';
    END IF;
    
    IF NOT EXISTS (SELECT FROM pg_trigger WHERE tgname = 'review_like_notification_trigger') THEN
        RAISE EXCEPTION 'Review like notification trigger does not exist';
    END IF;
    
    IF NOT EXISTS (SELECT FROM pg_trigger WHERE tgname = 'discovery_like_notification_trigger') THEN
        RAISE EXCEPTION 'Discovery like notification trigger does not exist';
    END IF;
    
    IF NOT EXISTS (SELECT FROM pg_trigger WHERE tgname = 'review_comment_notification_trigger') THEN
        RAISE EXCEPTION 'Review comment notification trigger does not exist';
    END IF;
    
    IF NOT EXISTS (SELECT FROM pg_trigger WHERE tgname = 'discovery_comment_notification_trigger') THEN
        RAISE EXCEPTION 'Discovery comment notification trigger does not exist';
    END IF;
    
    RAISE NOTICE 'All notification database fixes applied successfully!';
END $$; 