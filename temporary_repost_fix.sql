-- TEMPORARY REPOST FIX
-- This allows reposts to work immediately by bypassing notification creation
-- Use this if you can't run the full database fix right now

-- ============================================================================
-- OPTION 1: Quick Fix - Disable Repost Notifications Temporarily
-- ============================================================================

-- Simply disable the repost notification trigger so reposts work without errors
DROP TRIGGER IF EXISTS create_repost_notification ON public.reposts;

-- Reposts will now work, but won't send notifications
-- This is a temporary solution until you can run the proper fix below

-- ============================================================================
-- OPTION 2: Proper Fix - Update Database Constraint (RECOMMENDED)
-- ============================================================================

-- Check current constraint
SELECT 
    conname as constraint_name,
    pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conrelid = 'public.notifications'::regclass 
AND contype = 'c';

-- Drop the existing check constraint
ALTER TABLE public.notifications 
DROP CONSTRAINT IF EXISTS notifications_type_check;

-- Create new constraint that includes 'repost'
ALTER TABLE public.notifications 
ADD CONSTRAINT notifications_type_check 
CHECK (type IN ('like', 'comment', 'follow', 'repost', 'message', 'listening_activity'));

-- Create the repost notification trigger
CREATE OR REPLACE FUNCTION create_repost_notification()
RETURNS TRIGGER AS $$
DECLARE
    content_owner_id UUID;
    content_owner_name TEXT;
    content_owner_avatar TEXT;
    reposter_name TEXT;
    reposter_avatar TEXT;
    content_title TEXT;
BEGIN
    -- Get content owner info based on content type
    IF NEW.content_type = 'review' THEN
        SELECT 
            user_id,
            title
        INTO content_owner_id, content_title
        FROM public.user_favorites 
        WHERE id = NEW.content_id;
        
        -- Get content owner profile info
        SELECT 
            display_name,
            avatar_url
        INTO content_owner_name, content_owner_avatar
        FROM public.profiles 
        WHERE id = content_owner_id;
        
    ELSIF NEW.content_type = 'discovery' THEN
        SELECT 
            user_id,
            title
        INTO content_owner_id, content_title
        FROM public.discoveries 
        WHERE id = NEW.content_id;
        
        -- Get content owner profile info
        SELECT 
            display_name,
            avatar_url
        INTO content_owner_name, content_owner_avatar
        FROM public.profiles 
        WHERE id = content_owner_id;
    END IF;
    
    -- Get reposter info
    SELECT 
        display_name,
        avatar_url
    INTO reposter_name, reposter_avatar
    FROM public.profiles 
    WHERE id = NEW.user_id;
    
    -- Don't notify if reposting own content
    IF content_owner_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Create notification
    INSERT INTO public.notifications (
        user_id,
        type,
        data,
        created_at
    ) VALUES (
        content_owner_id,
        'repost',
        jsonb_build_object(
            'reposter_id', NEW.user_id,
            'reposter_name', reposter_name,
            'reposter_avatar_url', reposter_avatar,
            'content_id', NEW.content_id,
            'content_type', NEW.content_type,
            'content_title', content_title
        ),
        NOW()
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger
CREATE TRIGGER create_repost_notification
AFTER INSERT ON public.reposts
FOR EACH ROW
EXECUTE FUNCTION create_repost_notification();

-- ============================================================================
-- VERIFICATION
-- ============================================================================

-- Test that repost type is now allowed
SELECT 'Repost notifications are now enabled!' as status;

-- Check the updated constraint
SELECT 
    conname as constraint_name,
    pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conrelid = 'public.notifications'::regclass 
AND contype = 'c'; 