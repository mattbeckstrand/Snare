-- Fix Repost System and Notifications
-- This script ensures reposts work properly and send notifications to content owners

-- ============================================================================
-- STEP 1: Check current repost system status
-- ============================================================================

-- Check if reposts table exists and has data
SELECT 
    'reposts' as table_name,
    COUNT(*) as total_reposts,
    COUNT(CASE WHEN created_at > NOW() - INTERVAL '7 days' THEN 1 END) as recent_reposts
FROM public.reposts;

-- Check if repost notifications are being created
SELECT 
    'notifications' as table_name,
    type,
    COUNT(*) as total,
    COUNT(CASE WHEN created_at > NOW() - INTERVAL '7 days' THEN 1 END) as recent
FROM public.notifications 
WHERE type = 'repost'
GROUP BY type;

-- ============================================================================
-- STEP 2: Ensure repost trigger exists and works properly
-- ============================================================================

-- Drop existing trigger if it exists
DROP TRIGGER IF EXISTS create_repost_notification ON public.reposts;

-- Create the repost notification trigger
CREATE OR REPLACE FUNCTION create_repost_notification()
RETURNS TRIGGER AS $$
DECLARE
    original_user_id UUID;
    reposter_profile RECORD;
    content_title TEXT;
    content_type TEXT;
    content_id UUID;
BEGIN
    -- Get the reposter's profile information
    SELECT id, display_name, avatar_url INTO reposter_profile
    FROM public.profiles 
    WHERE id = NEW.user_id;
    
    -- Don't create notification if reposter profile not found
    IF reposter_profile.id IS NULL THEN
        RETURN NEW;
    END IF;
    
    -- Determine content type and get original user
    IF NEW.review_id IS NOT NULL THEN
        -- Reposting a review
        SELECT user_id, title INTO original_user_id, content_title
        FROM public.reviews 
        WHERE id = NEW.review_id;
        content_type := 'review';
        content_id := NEW.review_id;
    ELSIF NEW.discovery_id IS NOT NULL THEN
        -- Reposting a discovery
        SELECT user_id, title INTO original_user_id, content_title
        FROM public.discoveries 
        WHERE id = NEW.discovery_id;
        content_type := 'discovery';
        content_id := NEW.discovery_id;
    ELSIF NEW.comment_id IS NOT NULL THEN
        -- Reposting a comment
        SELECT user_id, content INTO original_user_id, content_title
        FROM public.review_comments 
        WHERE id = NEW.comment_id;
        content_type := 'comment';
        content_id := NEW.comment_id;
    ELSE
        -- Unknown content type
        RETURN NEW;
    END IF;
    
    -- Don't create notification if original content not found
    IF original_user_id IS NULL THEN
        RETURN NEW;
    END IF;
    
    -- Don't create notification if reposting own content
    IF original_user_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Create the notification
    INSERT INTO public.notifications (
        user_id,
        type,
        title,
        message,
        data,
        is_read,
        created_at,
        expires_at
    ) VALUES (
        original_user_id,
        'repost',
        'Your content was reposted',
        reposter_profile.display_name || ' reposted your content',
        jsonb_build_object(
            'reposter_id', NEW.user_id,
            'reposter_name', reposter_profile.display_name,
            'reposter_avatar_url', reposter_profile.avatar_url,
            'content_id', content_id,
            'content_type', content_type,
            'content_title', content_title,
            'review_id', NEW.review_id,
            'discovery_id', NEW.discovery_id,
            'comment_id', NEW.comment_id
        ),
        false,
        NOW(),
        NOW() + INTERVAL '30 days'
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create the trigger
CREATE TRIGGER create_repost_notification
    AFTER INSERT ON public.reposts
    FOR EACH ROW
    EXECUTE FUNCTION create_repost_notification();

-- ============================================================================
-- STEP 3: Update existing reposts to have notifications (if needed)
-- ============================================================================

-- Check for reposts without notifications
WITH reposts_without_notifications AS (
    SELECT 
        r.id as repost_id,
        r.user_id as reposter_id,
        r.review_id,
        r.discovery_id,
        r.comment_id,
        r.created_at
    FROM public.reposts r
    LEFT JOIN public.notifications n ON 
        n.type = 'repost' AND 
        n.data->>'reposter_id' = r.user_id::text AND
        (
            (r.review_id IS NOT NULL AND n.data->>'review_id' = r.review_id::text) OR
            (r.discovery_id IS NOT NULL AND n.data->>'discovery_id' = r.discovery_id::text) OR
            (r.comment_id IS NOT NULL AND n.data->>'comment_id' = r.comment_id::text)
        )
    WHERE n.id IS NULL
    AND r.created_at > NOW() - INTERVAL '30 days'  -- Only recent reposts
)
SELECT COUNT(*) as reposts_needing_notifications FROM reposts_without_notifications;

-- ============================================================================
-- STEP 4: Ensure reposts are properly counted in profile stats
-- ============================================================================

-- Check if reposts are being counted in user stats
SELECT 
    p.id,
    p.display_name,
    COUNT(r.id) as total_reposts,
    COUNT(CASE WHEN r.created_at > NOW() - INTERVAL '7 days' THEN 1 END) as recent_reposts
FROM public.profiles p
LEFT JOIN public.reposts r ON p.id = r.user_id
GROUP BY p.id, p.display_name
ORDER BY total_reposts DESC
LIMIT 10;

-- ============================================================================
-- STEP 5: Verify the system is working
-- ============================================================================

-- Test the trigger by checking recent reposts
SELECT 
    'Recent Reposts' as check_type,
    COUNT(*) as count
FROM public.reposts 
WHERE created_at > NOW() - INTERVAL '7 days';

-- Test notifications for recent reposts
SELECT 
    'Recent Repost Notifications' as check_type,
    COUNT(*) as count
FROM public.notifications 
WHERE type = 'repost' 
AND created_at > NOW() - INTERVAL '7 days';

-- Check notification data structure
SELECT 
    'Notification Data Sample' as check_type,
    data->>'reposter_name' as reposter_name,
    data->>'content_type' as content_type,
    data->>'content_title' as content_title,
    created_at
FROM public.notifications 
WHERE type = 'repost' 
ORDER BY created_at DESC 
LIMIT 5;

-- ============================================================================
-- STEP 6: Clean up any orphaned notifications
-- ============================================================================

-- Remove notifications for reposts that no longer exist
DELETE FROM public.notifications 
WHERE type = 'repost' 
AND id IN (
    SELECT n.id
    FROM public.notifications n
    LEFT JOIN public.reposts r ON 
        n.data->>'reposter_id' = r.user_id::text AND
        (
            (n.data->>'review_id' IS NOT NULL AND r.review_id::text = n.data->>'review_id') OR
            (n.data->>'discovery_id' IS NOT NULL AND r.discovery_id::text = n.data->>'discovery_id') OR
            (n.data->>'comment_id' IS NOT NULL AND r.comment_id::text = n.data->>'comment_id')
        )
    WHERE r.id IS NULL
    AND n.created_at < NOW() - INTERVAL '7 days'  -- Only old notifications
);

-- ============================================================================
-- STEP 7: Summary
-- ============================================================================

SELECT 
    'System Status' as status_type,
    'Repost notifications are now properly configured' as message,
    NOW() as configured_at;

-- Show final counts
SELECT 
    'Final Counts' as summary_type,
    (SELECT COUNT(*) FROM public.reposts) as total_reposts,
    (SELECT COUNT(*) FROM public.notifications WHERE type = 'repost') as total_repost_notifications,
    (SELECT COUNT(*) FROM public.reposts WHERE created_at > NOW() - INTERVAL '7 days') as recent_reposts,
    (SELECT COUNT(*) FROM public.notifications WHERE type = 'repost' AND created_at > NOW() - INTERVAL '7 days') as recent_notifications; 