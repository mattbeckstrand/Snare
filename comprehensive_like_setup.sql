-- Comprehensive Like Functionality Setup Script
-- This script sets up all necessary tables, triggers, and functions for likes and notifications

-- Enable UUID extension if not already enabled
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ================================
-- 1. COMMENT_LIKES TABLE
-- ================================

-- Create comment_likes table if it doesn't exist
CREATE TABLE IF NOT EXISTS public.comment_likes (
    id uuid NOT NULL DEFAULT uuid_generate_v4(),
    user_id uuid NOT NULL,
    comment_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT comment_likes_pkey PRIMARY KEY (id),
    CONSTRAINT comment_likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
    CONSTRAINT comment_likes_unique_user_comment UNIQUE (user_id, comment_id)
);

-- Create indexes for comment_likes
CREATE INDEX IF NOT EXISTS comment_likes_user_id_idx ON public.comment_likes(user_id);
CREATE INDEX IF NOT EXISTS comment_likes_comment_id_idx ON public.comment_likes(comment_id);
CREATE INDEX IF NOT EXISTS comment_likes_created_at_idx ON public.comment_likes(created_at DESC);

-- Enable RLS for comment_likes
ALTER TABLE public.comment_likes ENABLE ROW LEVEL SECURITY;

-- Create policies for comment_likes
DROP POLICY IF EXISTS "Comment likes are viewable by everyone." ON public.comment_likes;
CREATE POLICY "Comment likes are viewable by everyone." ON public.comment_likes
    FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can create their own comment likes." ON public.comment_likes;
CREATE POLICY "Users can create their own comment likes." ON public.comment_likes
    FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own comment likes." ON public.comment_likes;
CREATE POLICY "Users can delete their own comment likes." ON public.comment_likes
    FOR DELETE USING (auth.uid() = user_id);

-- ================================
-- 2. DISCOVERY_LIKES TABLE
-- ================================

-- Create discovery_likes table if it doesn't exist
CREATE TABLE IF NOT EXISTS public.discovery_likes (
    id uuid NOT NULL DEFAULT uuid_generate_v4(),
    user_id uuid NOT NULL,
    discovery_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT discovery_likes_pkey PRIMARY KEY (id),
    CONSTRAINT discovery_likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
    CONSTRAINT discovery_likes_discovery_id_fkey FOREIGN KEY (discovery_id) REFERENCES public.discoveries(id) ON DELETE CASCADE,
    CONSTRAINT discovery_likes_unique_user_discovery UNIQUE (user_id, discovery_id)
);

-- Create indexes for discovery_likes
CREATE INDEX IF NOT EXISTS discovery_likes_user_id_idx ON public.discovery_likes(user_id);
CREATE INDEX IF NOT EXISTS discovery_likes_discovery_id_idx ON public.discovery_likes(discovery_id);
CREATE INDEX IF NOT EXISTS discovery_likes_created_at_idx ON public.discovery_likes(created_at DESC);

-- Enable RLS for discovery_likes
ALTER TABLE public.discovery_likes ENABLE ROW LEVEL SECURITY;

-- Create policies for discovery_likes
DROP POLICY IF EXISTS "Discovery likes are viewable by everyone." ON public.discovery_likes;
CREATE POLICY "Discovery likes are viewable by everyone." ON public.discovery_likes
    FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can create their own discovery likes." ON public.discovery_likes;
CREATE POLICY "Users can create their own discovery likes." ON public.discovery_likes
    FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own discovery likes." ON public.discovery_likes;
CREATE POLICY "Users can delete their own discovery likes." ON public.discovery_likes
    FOR DELETE USING (auth.uid() = user_id);

-- ================================
-- 3. NOTIFICATION FUNCTIONS
-- ================================

-- Function to create discovery like notifications
CREATE OR REPLACE FUNCTION public.create_discovery_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    discovery_owner_id uuid;
    liker_profile public.profiles%ROWTYPE;
    liker_name text;
BEGIN
    -- Get the discovery owner
    SELECT user_id INTO discovery_owner_id
    FROM public.discoveries
    WHERE id = NEW.discovery_id;
    
    -- Don't create notification if user is liking their own discovery
    IF discovery_owner_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Get the liker's profile
    SELECT * INTO liker_profile
    FROM public.profiles
    WHERE id = NEW.user_id;
    
    liker_name := COALESCE(liker_profile.display_name, liker_profile.username, 'Someone');
    
    -- Create notification
    INSERT INTO public.notifications (
        user_id,
        type,
        title,
        message,
        data,
        expires_at
    ) VALUES (
        discovery_owner_id,
        'like',
        'New Like',
        liker_name || ' liked your discovery.',
        jsonb_build_object(
            'reviewId', NEW.discovery_id,
            'likerId', NEW.user_id,
            'likerName', liker_name,
            'likerAvatarUrl', liker_profile.avatar_url,
            'reviewType', 'discovery'
        ),
        NOW() + INTERVAL '30 days'
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to create review comment like notifications
CREATE OR REPLACE FUNCTION public.create_review_comment_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    comment_author_id uuid;
    liker_profile public.profiles%ROWTYPE;
    liker_name text;
    comment_content text;
    review_id_str text;
BEGIN
    -- Get the comment author and content
    SELECT author_id, content, review_id INTO comment_author_id, comment_content, review_id_str
    FROM public.review_comments
    WHERE id = NEW.comment_id;
    
    -- Don't create notification if user is liking their own comment
    IF comment_author_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Get the liker's profile
    SELECT * INTO liker_profile
    FROM public.profiles
    WHERE id = NEW.user_id;
    
    liker_name := COALESCE(liker_profile.display_name, liker_profile.username, 'Someone');
    
    -- Create notification
    INSERT INTO public.notifications (
        user_id,
        type,
        title,
        message,
        data,
        expires_at
    ) VALUES (
        comment_author_id,
        'like',
        'New Like',
        liker_name || ' liked your comment.',
        jsonb_build_object(
            'reviewId', review_id_str,
            'commentId', NEW.comment_id,
            'likerId', NEW.user_id,
            'likerName', liker_name,
            'likerAvatarUrl', liker_profile.avatar_url,
            'commentContent', LEFT(comment_content, 100),
            'reviewType', 'review'
        ),
        NOW() + INTERVAL '30 days'
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to create discovery comment like notifications
CREATE OR REPLACE FUNCTION public.create_discovery_comment_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    comment_author_id uuid;
    liker_profile public.profiles%ROWTYPE;
    liker_name text;
    comment_content text;
    discovery_id_str text;
BEGIN
    -- Get the comment author and content
    SELECT author_id, content, discovery_id INTO comment_author_id, comment_content, discovery_id_str
    FROM public.discovery_comments
    WHERE id = NEW.comment_id;
    
    -- Don't create notification if user is liking their own comment
    IF comment_author_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Get the liker's profile
    SELECT * INTO liker_profile
    FROM public.profiles
    WHERE id = NEW.user_id;
    
    liker_name := COALESCE(liker_profile.display_name, liker_profile.username, 'Someone');
    
    -- Create notification
    INSERT INTO public.notifications (
        user_id,
        type,
        title,
        message,
        data,
        expires_at
    ) VALUES (
        comment_author_id,
        'like',
        'New Like',
        liker_name || ' liked your comment.',
        jsonb_build_object(
            'reviewId', discovery_id_str,
            'commentId', NEW.comment_id,
            'likerId', NEW.user_id,
            'likerName', liker_name,
            'likerAvatarUrl', liker_profile.avatar_url,
            'commentContent', LEFT(comment_content, 100),
            'reviewType', 'discovery'
        ),
        NOW() + INTERVAL '30 days'
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ================================
-- 4. TRIGGERS
-- ================================

-- Drop existing triggers if they exist
DROP TRIGGER IF EXISTS create_discovery_like_notification_trigger ON public.discovery_likes;
DROP TRIGGER IF EXISTS create_review_comment_like_notification_trigger ON public.comment_likes;
DROP TRIGGER IF EXISTS create_discovery_comment_like_notification_trigger ON public.comment_likes;

-- Create trigger for discovery like notifications
CREATE TRIGGER create_discovery_like_notification_trigger
    AFTER INSERT ON public.discovery_likes
    FOR EACH ROW
    EXECUTE FUNCTION public.create_discovery_like_notification();

-- Create trigger for review comment like notifications
-- This trigger fires when a comment_like is created and the comment is a review comment
CREATE TRIGGER create_review_comment_like_notification_trigger
    AFTER INSERT ON public.comment_likes
    FOR EACH ROW
    WHEN (EXISTS (SELECT 1 FROM public.review_comments WHERE id = NEW.comment_id))
    EXECUTE FUNCTION public.create_review_comment_like_notification();

-- Create trigger for discovery comment like notifications
-- This trigger fires when a comment_like is created and the comment is a discovery comment
CREATE TRIGGER create_discovery_comment_like_notification_trigger
    AFTER INSERT ON public.comment_likes
    FOR EACH ROW
    WHEN (EXISTS (SELECT 1 FROM public.discovery_comments WHERE id = NEW.comment_id))
    EXECUTE FUNCTION public.create_discovery_comment_like_notification();

-- ================================
-- 5. PERMISSIONS
-- ================================

-- Grant permissions
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT ALL ON public.comment_likes TO anon, authenticated;
GRANT ALL ON public.discovery_likes TO anon, authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated;

-- ================================
-- 6. UPDATE EXISTING NOTIFICATIONS
-- ================================

-- Update existing like notifications to include avatar URLs
UPDATE public.notifications 
SET data = jsonb_set(
    data, 
    '{likerAvatarUrl}', 
    (SELECT to_jsonb(profiles.avatar_url) 
     FROM public.profiles 
     WHERE profiles.id = (data->>'likerId')::uuid
     LIMIT 1)
)
WHERE type = 'like' 
AND data->>'likerId' IS NOT NULL 
AND data->>'likerAvatarUrl' IS NULL;

-- Update existing comment notifications to include avatar URLs
UPDATE public.notifications 
SET data = jsonb_set(
    data, 
    '{commenterAvatarUrl}', 
    (SELECT to_jsonb(profiles.avatar_url) 
     FROM public.profiles 
     WHERE profiles.id = (data->>'commenterId')::uuid
     LIMIT 1)
)
WHERE type = 'comment' 
AND data->>'commenterId' IS NOT NULL 
AND data->>'commenterAvatarUrl' IS NULL;

-- Success message
SELECT 'Comprehensive like functionality setup completed successfully!' as status;

-- Show current state
SELECT 'FINAL STATE' as step;
SELECT 
    'comment_likes' as table_name,
    COUNT(*) as total_count
FROM public.comment_likes
UNION ALL
SELECT 
    'discovery_likes' as table_name,
    COUNT(*) as total_count
FROM public.discovery_likes
UNION ALL
SELECT 
    'notifications' as table_name,
    COUNT(*) as total_count
FROM public.notifications
WHERE type = 'like'; 