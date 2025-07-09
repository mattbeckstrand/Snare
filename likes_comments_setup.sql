-- LIKES AND COMMENTS SYSTEM SETUP
-- Run this in your Supabase SQL Editor to add likes and comments functionality

-- 1. REVIEW LIKES TABLE
CREATE TABLE IF NOT EXISTS public.review_likes (
  id uuid NOT NULL DEFAULT uuid_generate_v4(),
  user_id uuid NOT NULL,
  review_id uuid NOT NULL,
  created_at timestamp with time zone DEFAULT now(),
  CONSTRAINT review_likes_pkey PRIMARY KEY (id),
  CONSTRAINT review_likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
  CONSTRAINT review_likes_review_id_fkey FOREIGN KEY (review_id) REFERENCES public.reviews(id) ON DELETE CASCADE,
  CONSTRAINT review_likes_unique_user_review UNIQUE (user_id, review_id)
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS review_likes_user_id_idx ON public.review_likes(user_id);
CREATE INDEX IF NOT EXISTS review_likes_review_id_idx ON public.review_likes(review_id);
CREATE INDEX IF NOT EXISTS review_likes_created_at_idx ON public.review_likes(created_at DESC);

-- 2. REVIEW COMMENTS TABLE
CREATE TABLE IF NOT EXISTS public.review_comments (
  id uuid NOT NULL DEFAULT uuid_generate_v4(),
  review_id uuid NOT NULL,
  author_id uuid NOT NULL,
  content text NOT NULL,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  CONSTRAINT review_comments_pkey PRIMARY KEY (id),
  CONSTRAINT review_comments_review_id_fkey FOREIGN KEY (review_id) REFERENCES public.reviews(id) ON DELETE CASCADE,
  CONSTRAINT review_comments_author_id_fkey FOREIGN KEY (author_id) REFERENCES public.profiles(id) ON DELETE CASCADE
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS review_comments_review_id_idx ON public.review_comments(review_id);
CREATE INDEX IF NOT EXISTS review_comments_author_id_idx ON public.review_comments(author_id);
CREATE INDEX IF NOT EXISTS review_comments_created_at_idx ON public.review_comments(created_at DESC);

-- 3. NOTIFICATIONS TABLE
CREATE TABLE IF NOT EXISTS public.notifications (
  id uuid NOT NULL DEFAULT uuid_generate_v4(),
  user_id uuid NOT NULL,
  type text NOT NULL CHECK (type = ANY (ARRAY['like'::text, 'comment'::text, 'follow'::text, 'message'::text, 'listening_activity'::text])),
  title text NOT NULL,
  message text NOT NULL,
  data jsonb,
  is_read boolean DEFAULT false,
  created_at timestamp with time zone DEFAULT now(),
  expires_at timestamp with time zone DEFAULT (now() + interval '30 days'),
  CONSTRAINT notifications_pkey PRIMARY KEY (id),
  CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS notifications_user_id_idx ON public.notifications(user_id);
CREATE INDEX IF NOT EXISTS notifications_created_at_idx ON public.notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS notifications_is_read_idx ON public.notifications(is_read);
CREATE INDEX IF NOT EXISTS notifications_expires_at_idx ON public.notifications(expires_at);

-- 4. ENABLE ROW LEVEL SECURITY (RLS)
ALTER TABLE public.review_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.review_comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

-- 5. CREATE RLS POLICIES

-- Review Likes Policies
DROP POLICY IF EXISTS "Review likes are viewable by everyone." ON public.review_likes;
CREATE POLICY "Review likes are viewable by everyone." ON public.review_likes
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can manage their own likes." ON public.review_likes;
CREATE POLICY "Users can manage their own likes." ON public.review_likes
  FOR ALL USING (auth.uid() = user_id);

-- Review Comments Policies
DROP POLICY IF EXISTS "Review comments are viewable by everyone." ON public.review_comments;
CREATE POLICY "Review comments are viewable by everyone." ON public.review_comments
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can create comments." ON public.review_comments;
CREATE POLICY "Users can create comments." ON public.review_comments
  FOR INSERT WITH CHECK (auth.uid() = author_id);

DROP POLICY IF EXISTS "Users can manage their own comments." ON public.review_comments;
CREATE POLICY "Users can manage their own comments." ON public.review_comments
  FOR UPDATE USING (auth.uid() = author_id);

DROP POLICY IF EXISTS "Users can delete their own comments." ON public.review_comments;
CREATE POLICY "Users can delete their own comments." ON public.review_comments
  FOR DELETE USING (auth.uid() = author_id);

-- Notifications Policies
DROP POLICY IF EXISTS "Users can view their own notifications." ON public.notifications;
CREATE POLICY "Users can view their own notifications." ON public.notifications
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own notifications." ON public.notifications;
CREATE POLICY "Users can update their own notifications." ON public.notifications
  FOR UPDATE USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Service can create notifications." ON public.notifications;
CREATE POLICY "Service can create notifications." ON public.notifications
  FOR INSERT WITH CHECK (true);

-- 6. CREATE FUNCTIONS FOR AUTOMATIC NOTIFICATIONS

-- Function to create a notification for review likes
CREATE OR REPLACE FUNCTION public.create_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    review_owner_id uuid;
    review_title text;
    review_type text;
    liker_name text;
BEGIN
    -- Get the review owner and details
    SELECT r.user_id, r.title, r.item_type
    INTO review_owner_id, review_title, review_type
    FROM public.reviews r
    WHERE r.id = NEW.review_id;
    
    -- Get the liker's name
    SELECT COALESCE(p.display_name, p.username)
    INTO liker_name
    FROM public.profiles p
    WHERE p.id = NEW.user_id;
    
    -- Don't create notification if user liked their own review
    IF review_owner_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Check if the review owner has likes notifications enabled
    IF EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = review_owner_id
        AND (p.notification_settings->>'likes')::boolean = true
    ) THEN
        -- Create notification
        INSERT INTO public.notifications (user_id, type, title, message, data)
        VALUES (
            review_owner_id,
            'like',
            'New Like',
            liker_name || ' liked your ' || review_type || ' review of "' || COALESCE(review_title, 'Unknown') || '"',
            jsonb_build_object(
                'review_id', NEW.review_id::text,
                'liker_id', NEW.user_id::text,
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
CREATE OR REPLACE FUNCTION public.create_comment_notification()
RETURNS TRIGGER AS $$
DECLARE
    review_owner_id uuid;
    review_title text;
    review_type text;
    commenter_name text;
BEGIN
    -- Get the review owner and details
    SELECT r.user_id, r.title, r.item_type
    INTO review_owner_id, review_title, review_type
    FROM public.reviews r
    WHERE r.id = NEW.review_id;
    
    -- Get the commenter's name
    SELECT COALESCE(p.display_name, p.username)
    INTO commenter_name
    FROM public.profiles p
    WHERE p.id = NEW.author_id;
    
    -- Don't create notification if user commented on their own review
    IF review_owner_id = NEW.author_id THEN
        RETURN NEW;
    END IF;
    
    -- Check if the review owner has comment notifications enabled
    IF EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = review_owner_id
        AND (p.notification_settings->>'comments')::boolean = true
    ) THEN
        -- Create notification
        INSERT INTO public.notifications (user_id, type, title, message, data)
        VALUES (
            review_owner_id,
            'comment',
            'New Comment',
            commenter_name || ' commented on your ' || review_type || ' review of "' || COALESCE(review_title, 'Unknown') || '"',
            jsonb_build_object(
                'review_id', NEW.review_id::text,
                'comment_id', NEW.id::text,
                'commenter_id', NEW.author_id::text,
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

-- Function to update comment timestamp
CREATE OR REPLACE FUNCTION public.update_review_comment_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Function to clean up expired notifications
CREATE OR REPLACE FUNCTION public.cleanup_expired_notifications()
RETURNS void AS $$
BEGIN
    DELETE FROM public.notifications
    WHERE expires_at < now();
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 7. CREATE TRIGGERS

-- Drop existing triggers if they exist
DROP TRIGGER IF EXISTS create_like_notification_trigger ON public.review_likes;
DROP TRIGGER IF EXISTS create_comment_notification_trigger ON public.review_comments;
DROP TRIGGER IF EXISTS update_review_comment_timestamp_trigger ON public.review_comments;

-- Trigger for like notifications
CREATE TRIGGER create_like_notification_trigger
    AFTER INSERT ON public.review_likes
    FOR EACH ROW
    EXECUTE FUNCTION public.create_like_notification();

-- Trigger for comment notifications
CREATE TRIGGER create_comment_notification_trigger
    AFTER INSERT ON public.review_comments
    FOR EACH ROW
    EXECUTE FUNCTION public.create_comment_notification();

-- Trigger to update updated_at on review_comments
CREATE TRIGGER update_review_comment_timestamp_trigger
    BEFORE UPDATE ON public.review_comments
    FOR EACH ROW
    EXECUTE FUNCTION public.update_review_comment_timestamp();

-- 8. GRANT PERMISSIONS
GRANT ALL ON public.review_likes TO authenticated, anon;
GRANT ALL ON public.review_comments TO authenticated, anon;
GRANT ALL ON public.notifications TO authenticated, anon;

-- 9. ADD COMMENTS FOR DOCUMENTATION
COMMENT ON TABLE public.review_likes IS 'Likes on user reviews';
COMMENT ON TABLE public.review_comments IS 'Comments on user reviews';
COMMENT ON TABLE public.notifications IS 'User notifications for likes, comments, follows, etc.';

-- 10. SUCCESS MESSAGE
SELECT 'Review likes, comments, and notifications system setup completed successfully!' as status; 