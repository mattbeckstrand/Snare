-- Comprehensive Repost Fix for Comments, Reviews, and Discoveries
-- This script ensures reposts work properly for all content types

-- ============================================================================
-- STEP 1: Ensure reposts table exists with proper structure
-- ============================================================================

-- Create reposts table if it doesn't exist
CREATE TABLE IF NOT EXISTS public.reposts (
    id uuid NOT NULL DEFAULT uuid_generate_v4(),
    user_id uuid NOT NULL,
    content_type text NOT NULL CHECK (content_type IN ('review', 'discovery', 'comment')),
    content_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT reposts_pkey PRIMARY KEY (id),
    CONSTRAINT reposts_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
    CONSTRAINT reposts_unique_user_content UNIQUE (user_id, content_type, content_id)
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS reposts_user_id_idx ON public.reposts(user_id);
CREATE INDEX IF NOT EXISTS reposts_content_type_idx ON public.reposts(content_type);
CREATE INDEX IF NOT EXISTS reposts_content_id_idx ON public.reposts(content_id);
CREATE INDEX IF NOT EXISTS reposts_created_at_idx ON public.reposts(created_at DESC);
CREATE INDEX IF NOT EXISTS reposts_user_content_type_idx ON public.reposts(user_id, content_type);

-- ============================================================================
-- STEP 2: Enable Row Level Security (RLS) for reposts
-- ============================================================================

ALTER TABLE public.reposts ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Reposts are viewable by everyone." ON public.reposts;
DROP POLICY IF EXISTS "Users can create their own reposts." ON public.reposts;
DROP POLICY IF EXISTS "Users can delete their own reposts." ON public.reposts;

-- Create RLS policies
CREATE POLICY "Reposts are viewable by everyone." ON public.reposts
    FOR SELECT USING (true);

CREATE POLICY "Users can create their own reposts." ON public.reposts
    FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can delete their own reposts." ON public.reposts
    FOR DELETE USING (auth.uid() = user_id);

-- ============================================================================
-- STEP 3: Update notification_settings to include reposts
-- ============================================================================

-- Update existing profiles to include repost notifications in their settings
UPDATE public.profiles 
SET notification_settings = notification_settings || '{"reposts": true}'::jsonb
WHERE notification_settings IS NOT NULL 
AND NOT (notification_settings ? 'reposts');

-- Set default for profiles without notification_settings
UPDATE public.profiles 
SET notification_settings = '{"likes": true, "comments": true, "messages": true, "listening_activity": true, "reposts": true}'::jsonb
WHERE notification_settings IS NULL;

-- ============================================================================
-- STEP 4: Create improved repost notification trigger
-- ============================================================================

-- Drop existing trigger if it exists
DROP TRIGGER IF EXISTS create_repost_notification_trigger ON public.reposts;

-- Create improved repost notification function
CREATE OR REPLACE FUNCTION public.create_repost_notification()
RETURNS TRIGGER AS $$
DECLARE
    content_owner_id uuid;
    reposter_profile public.profiles%ROWTYPE;
    reposter_name text;
    content_title text;
    content_type text;
    comment_content text;
    parent_content_id uuid;
    parent_content_type text;
BEGIN
    -- Get the reposter's profile
    SELECT * INTO reposter_profile
    FROM public.profiles
    WHERE id = NEW.user_id;
    
    reposter_name := COALESCE(reposter_profile.display_name, reposter_profile.username, 'Someone');
    
    -- Get content details based on content type
    IF NEW.content_type = 'review' THEN
        SELECT r.user_id, r.title, r.item_type
        INTO content_owner_id, content_title, content_type
        FROM public.reviews r
        WHERE r.id = NEW.content_id;
        
    ELSIF NEW.content_type = 'discovery' THEN
        SELECT d.user_id, d.title, 'discovery'
        INTO content_owner_id, content_title, content_type
        FROM public.discoveries d
        WHERE d.id = NEW.content_id;
        
    ELSIF NEW.content_type = 'comment' THEN
        -- Check if it's a review comment or discovery comment
        IF EXISTS (SELECT 1 FROM public.review_comments WHERE id = NEW.content_id) THEN
            SELECT rc.author_id, rc.content, 'review', rc.review_id
            INTO content_owner_id, comment_content, content_type, parent_content_id
            FROM public.review_comments rc
            WHERE rc.id = NEW.content_id;
            content_title := 'comment';
            parent_content_type := 'review';
        ELSE
            SELECT dc.author_id, dc.content, 'discovery', dc.discovery_id
            INTO content_owner_id, comment_content, content_type, parent_content_id
            FROM public.discovery_comments dc
            WHERE dc.id = NEW.content_id;
            content_title := 'comment';
            parent_content_type := 'discovery';
        END IF;
    END IF;
    
    -- Don't create notification if content owner not found
    IF content_owner_id IS NULL THEN
        RETURN NEW;
    END IF;
    
    -- Don't create notification if user reposted their own content
    IF content_owner_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Check if the content owner has repost notifications enabled (default to true if not set)
    IF NOT EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = content_owner_id
        AND p.notification_settings IS NOT NULL
        AND (p.notification_settings->>'reposts')::boolean = false
    ) THEN
        -- Create notification
        INSERT INTO public.notifications (user_id, type, title, message, data)
        VALUES (
            content_owner_id,
            'repost',
            'New Repost',
            reposter_name || ' reposted your ' || content_type || (CASE WHEN content_title != 'comment' THEN ' "' || COALESCE(content_title, 'Unknown') || '"' ELSE ' comment' END),
            jsonb_build_object(
                'content_id', NEW.content_id,
                'content_type', NEW.content_type,
                'reposter_id', NEW.user_id,
                'reposter_name', reposter_name,
                'reposter_avatar_url', reposter_profile.avatar_url,
                'content_title', content_title,
                'comment_content', comment_content,
                'parent_content_id', parent_content_id,
                'parent_content_type', parent_content_type
            )
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create trigger for repost notifications
CREATE TRIGGER create_repost_notification_trigger
    AFTER INSERT ON public.reposts
    FOR EACH ROW
    EXECUTE FUNCTION public.create_repost_notification();

-- ============================================================================
-- STEP 5: Grant permissions
-- ============================================================================

GRANT SELECT, INSERT, DELETE ON public.reposts TO authenticated;

-- ============================================================================
-- STEP 6: Test and verify the setup
-- ============================================================================

-- Check if reposts table exists and has proper structure
SELECT 
    'reposts' as table_name,
    COUNT(*) as total_reposts,
    COUNT(CASE WHEN content_type = 'comment' THEN 1 END) as comment_reposts,
    COUNT(CASE WHEN content_type = 'review' THEN 1 END) as review_reposts,
    COUNT(CASE WHEN content_type = 'discovery' THEN 1 END) as discovery_reposts
FROM public.reposts;

-- Check if trigger exists
SELECT 
    trigger_name,
    event_manipulation,
    action_statement
FROM information_schema.triggers 
WHERE event_object_table = 'reposts';

-- Check notification settings
SELECT 
    COUNT(*) as total_profiles,
    COUNT(CASE WHEN notification_settings ? 'reposts' THEN 1 END) as profiles_with_repost_setting,
    COUNT(CASE WHEN (notification_settings->>'reposts')::boolean = true THEN 1 END) as profiles_with_reposts_enabled
FROM public.profiles;

-- Check recent repost notifications
SELECT 
    'repost_notifications' as check_type,
    COUNT(*) as total_repost_notifications,
    COUNT(CASE WHEN created_at > NOW() - INTERVAL '7 days' THEN 1 END) as recent_repost_notifications
FROM public.notifications 
WHERE type = 'repost';

-- Success message
SELECT 'Comprehensive repost fix completed successfully!' as status; 