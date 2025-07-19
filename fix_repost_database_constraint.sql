-- Fix Repost Database Constraint
-- This script fixes the notifications table constraint to allow 'repost' type

-- ============================================================================
-- STEP 1: Check current constraint
-- ============================================================================

-- Check the current constraint on notifications table
SELECT 
    conname as constraint_name,
    pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conrelid = 'public.notifications'::regclass 
AND contype = 'c';

-- ============================================================================
-- STEP 2: Drop the old constraint and create new one
-- ============================================================================

-- Drop the existing check constraint
ALTER TABLE public.notifications 
DROP CONSTRAINT IF EXISTS notifications_type_check;

-- Create new constraint that includes 'repost'
ALTER TABLE public.notifications 
ADD CONSTRAINT notifications_type_check 
CHECK (type IN ('like', 'comment', 'follow', 'repost', 'message', 'listening_activity'));

-- ============================================================================
-- STEP 3: Verify the fix
-- ============================================================================

-- Check that the new constraint is in place
SELECT 
    conname as constraint_name,
    pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conrelid = 'public.notifications'::regclass 
AND contype = 'c';

-- Test that repost type is now allowed
INSERT INTO public.notifications (user_id, type, data, created_at)
VALUES (
    (SELECT id FROM auth.users LIMIT 1),
    'repost',
    '{"test": "data"}'::jsonb,
    NOW()
) ON CONFLICT DO NOTHING;

-- Clean up test data
DELETE FROM public.notifications WHERE data->>'test' = 'data';

-- ============================================================================
-- STEP 4: Verify repost trigger exists and works
-- ============================================================================

-- Check if repost trigger exists
SELECT 
    trigger_name,
    event_manipulation,
    action_statement
FROM information_schema.triggers 
WHERE trigger_name LIKE '%repost%';

-- If trigger doesn't exist, create it
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.triggers 
        WHERE trigger_name = 'create_repost_notification'
    ) THEN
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
        
        RAISE NOTICE 'Created repost notification trigger';
    ELSE
        RAISE NOTICE 'Repost notification trigger already exists';
    END IF;
END $$;

-- ============================================================================
-- STEP 5: Final verification
-- ============================================================================

-- Show all notification types that are now allowed
SELECT 
    conname as constraint_name,
    pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conrelid = 'public.notifications'::regclass 
AND contype = 'c';

-- Show repost trigger
SELECT 
    trigger_name,
    event_manipulation,
    action_statement
FROM information_schema.triggers 
WHERE trigger_name = 'create_repost_notification';

RAISE NOTICE 'Repost system is now fully configured and ready to use!'; 