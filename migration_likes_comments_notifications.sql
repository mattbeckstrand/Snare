-- MIGRATION: Add review likes, comments, and notifications system
-- Run this in your Supabase SQL Editor to add the new tables and functionality

-- 1. REVIEW LIKES TABLE
CREATE TABLE IF NOT EXISTS review_likes (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  review_id UUID NOT NULL REFERENCES reviews(id) ON DELETE CASCADE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  UNIQUE(user_id, review_id)
);

-- Create indexes for faster querying
CREATE INDEX IF NOT EXISTS review_likes_user_id_idx ON review_likes(user_id);
CREATE INDEX IF NOT EXISTS review_likes_review_id_idx ON review_likes(review_id);
CREATE INDEX IF NOT EXISTS review_likes_created_at_idx ON review_likes(created_at DESC);

-- Add Row Level Security (RLS) policies for review_likes
ALTER TABLE review_likes ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Review likes are viewable by everyone." ON review_likes;
DROP POLICY IF EXISTS "Users can manage their own likes." ON review_likes;

-- Allow users to view all likes (public data)
CREATE POLICY "Review likes are viewable by everyone." ON review_likes
  FOR SELECT USING (true);

-- Allow users to like/unlike reviews
CREATE POLICY "Users can manage their own likes." ON review_likes
  FOR ALL USING (auth.uid() = user_id);

-- 2. REVIEW COMMENTS TABLE
CREATE TABLE IF NOT EXISTS review_comments (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  review_id UUID NOT NULL REFERENCES reviews(id) ON DELETE CASCADE,
  author_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create indexes for faster querying
CREATE INDEX IF NOT EXISTS review_comments_review_id_idx ON review_comments(review_id);
CREATE INDEX IF NOT EXISTS review_comments_author_id_idx ON review_comments(author_id);
CREATE INDEX IF NOT EXISTS review_comments_created_at_idx ON review_comments(created_at DESC);

-- Add Row Level Security (RLS) policies for review_comments
ALTER TABLE review_comments ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Review comments are viewable by everyone." ON review_comments;
DROP POLICY IF EXISTS "Users can create comments." ON review_comments;
DROP POLICY IF EXISTS "Users can manage their own comments." ON review_comments;
DROP POLICY IF EXISTS "Users can delete their own comments." ON review_comments;

-- Allow users to view all comments (public data)
CREATE POLICY "Review comments are viewable by everyone." ON review_comments
  FOR SELECT USING (true);

-- Allow users to create comments
CREATE POLICY "Users can create comments." ON review_comments
  FOR INSERT USING (auth.uid() = author_id);

-- Allow users to update/delete their own comments
CREATE POLICY "Users can manage their own comments." ON review_comments
  FOR UPDATE USING (auth.uid() = author_id);

CREATE POLICY "Users can delete their own comments." ON review_comments
  FOR DELETE USING (auth.uid() = author_id);

-- 3. NOTIFICATIONS TABLE
CREATE TABLE IF NOT EXISTS notifications (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('like', 'comment', 'follow', 'message', 'listening_activity')),
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  data JSONB, -- Additional data (e.g., review_id, comment_id, etc.)
  is_read BOOLEAN DEFAULT false,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  expires_at TIMESTAMP WITH TIME ZONE DEFAULT (NOW() + INTERVAL '30 days')
);

-- Create indexes for faster querying
CREATE INDEX IF NOT EXISTS notifications_user_id_idx ON notifications(user_id);
CREATE INDEX IF NOT EXISTS notifications_created_at_idx ON notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS notifications_is_read_idx ON notifications(is_read);
CREATE INDEX IF NOT EXISTS notifications_expires_at_idx ON notifications(expires_at);

-- Add Row Level Security (RLS) policies for notifications
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Users can view their own notifications." ON notifications;
DROP POLICY IF EXISTS "Users can update their own notifications." ON notifications;
DROP POLICY IF EXISTS "Service can create notifications." ON notifications;

-- Allow users to view only their own notifications
CREATE POLICY "Users can view their own notifications." ON notifications
  FOR SELECT USING (auth.uid() = user_id);

-- Allow users to update their own notifications (mark as read)
CREATE POLICY "Users can update their own notifications." ON notifications
  FOR UPDATE USING (auth.uid() = user_id);

-- Allow service/system to create notifications
CREATE POLICY "Service can create notifications." ON notifications
  FOR INSERT USING (true);

-- 4. FUNCTIONS FOR NOTIFICATION TRIGGERS

-- Function to create a notification for review likes
CREATE OR REPLACE FUNCTION create_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    review_owner_id UUID;
    review_title TEXT;
    review_type TEXT;
    liker_name TEXT;
BEGIN
    -- Get the review owner and details
    SELECT r.user_id, r.title, r.item_type
    INTO review_owner_id, review_title, review_type
    FROM reviews r
    WHERE r.id = NEW.review_id;
    
    -- Get the liker's name
    SELECT COALESCE(p.display_name, p.username)
    INTO liker_name
    FROM profiles p
    WHERE p.id = NEW.user_id;
    
    -- Don't create notification if user liked their own review
    IF review_owner_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Check if the review owner has likes notifications enabled
    IF EXISTS (
        SELECT 1 FROM profiles p
        WHERE p.id = review_owner_id
        AND (p.notification_settings->>'likes')::boolean = true
    ) THEN
        -- Create notification
        INSERT INTO notifications (user_id, type, title, message, data)
        VALUES (
            review_owner_id,
            'like',
            'New Like',
            liker_name || ' liked your ' || review_type || ' review of "' || COALESCE(review_title, 'Unknown') || '"',
            jsonb_build_object(
                'review_id', NEW.review_id::text,
                'liker_id', NEW.user_id,
                'liker_name', liker_name,
                'review_title', review_title,
                'review_type', review_type
            )
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to create a notification for review comments
CREATE OR REPLACE FUNCTION create_comment_notification()
RETURNS TRIGGER AS $$
DECLARE
    review_owner_id UUID;
    review_title TEXT;
    review_type TEXT;
    commenter_name TEXT;
BEGIN
    -- Get the review owner and details
    SELECT r.user_id, r.title, r.item_type
    INTO review_owner_id, review_title, review_type
    FROM reviews r
    WHERE r.id = NEW.review_id;
    
    -- Get the commenter's name
    SELECT COALESCE(p.display_name, p.username)
    INTO commenter_name
    FROM profiles p
    WHERE p.id = NEW.author_id;
    
    -- Don't create notification if user commented on their own review
    IF review_owner_id = NEW.author_id THEN
        RETURN NEW;
    END IF;
    
    -- Check if the review owner has comment notifications enabled
    IF EXISTS (
        SELECT 1 FROM profiles p
        WHERE p.id = review_owner_id
        AND (p.notification_settings->>'comments')::boolean = true
    ) THEN
        -- Create notification
        INSERT INTO notifications (user_id, type, title, message, data)
        VALUES (
            review_owner_id,
            'comment',
            'New Comment',
            commenter_name || ' commented on your ' || review_type || ' review of "' || COALESCE(review_title, 'Unknown') || '"',
            jsonb_build_object(
                'review_id', NEW.review_id::text,
                'comment_id', NEW.id,
                'commenter_id', NEW.author_id,
                'commenter_name', commenter_name,
                'review_title', review_title,
                'review_type', review_type,
                'comment_content', LEFT(NEW.content, 100)
            )
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to clean up expired notifications
CREATE OR REPLACE FUNCTION cleanup_expired_notifications()
RETURNS void AS $$
BEGIN
    DELETE FROM notifications
    WHERE expires_at < NOW();
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 5. CREATE TRIGGERS

-- Drop existing triggers if they exist
DROP TRIGGER IF EXISTS create_like_notification_trigger ON review_likes;
DROP TRIGGER IF EXISTS create_comment_notification_trigger ON review_comments;
DROP TRIGGER IF EXISTS update_review_comment_timestamp_trigger ON review_comments;

-- Trigger for like notifications
CREATE TRIGGER create_like_notification_trigger
    AFTER INSERT ON review_likes
    FOR EACH ROW
    EXECUTE FUNCTION create_like_notification();

-- Trigger for comment notifications
CREATE TRIGGER create_comment_notification_trigger
    AFTER INSERT ON review_comments
    FOR EACH ROW
    EXECUTE FUNCTION create_comment_notification();

-- Trigger to update updated_at on review_comments
CREATE OR REPLACE FUNCTION update_review_comment_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_review_comment_timestamp_trigger
    BEFORE UPDATE ON review_comments
    FOR EACH ROW
    EXECUTE FUNCTION update_review_comment_timestamp();

-- 6. GRANT PERMISSIONS
GRANT ALL ON review_likes TO authenticated, anon;
GRANT ALL ON review_comments TO authenticated, anon;
GRANT ALL ON notifications TO authenticated, anon;

-- Enable realtime subscriptions for notifications
-- Note: You'll need to enable this in the Supabase dashboard under Database > Replication
-- Add 'notifications', 'review_likes', 'review_comments' to the realtime publication

-- Add comments for documentation
COMMENT ON TABLE review_likes IS 'Likes on user reviews';
COMMENT ON TABLE review_comments IS 'Comments on user reviews';
COMMENT ON TABLE notifications IS 'User notifications for likes, comments, follows, etc.';

-- Success message
SELECT 'Review likes, comments, and notifications system migration completed successfully!' as status; 