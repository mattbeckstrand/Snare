-- Disable Repost Notifications
-- This script temporarily disables repost notifications for testing purposes

-- ============================================================================
-- STEP 1: Check current notification settings
-- ============================================================================

-- Check current notification types being created
SELECT 
    type,
    COUNT(*) as total_count,
    COUNT(CASE WHEN created_at > NOW() - INTERVAL '24 hours' THEN 1 END) as last_24h
FROM public.notifications 
GROUP BY type
ORDER BY total_count DESC;

-- ============================================================================
-- STEP 2: Temporarily disable repost notifications
-- ============================================================================

-- Drop the repost notification trigger
DROP TRIGGER IF EXISTS create_repost_notification ON public.reposts;

-- Keep the function for easy re-enabling later
-- The trigger can be recreated with:
-- CREATE TRIGGER create_repost_notification
-- AFTER INSERT ON public.reposts
-- FOR EACH ROW
-- EXECUTE FUNCTION create_repost_notification();

-- ============================================================================
-- STEP 3: Clean up existing repost notifications (optional)
-- ============================================================================

-- Count existing repost notifications
SELECT COUNT(*) as repost_notification_count
FROM public.notifications 
WHERE type = 'repost';

-- Uncomment the line below to delete existing repost notifications
-- DELETE FROM public.notifications WHERE type = 'repost';

-- ============================================================================
-- STEP 4: Verification
-- ============================================================================

-- Verify trigger is disabled
SELECT 
    trigger_name,
    event_manipulation,
    action_statement
FROM information_schema.triggers 
WHERE trigger_name = 'create_repost_notification';

-- Should return 0 rows if successfully disabled

RAISE NOTICE 'Repost notifications have been disabled. To re-enable, recreate the trigger.'; 