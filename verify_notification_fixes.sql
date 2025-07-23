-- Verification script for notification fixes
-- Run this after applying fix_notification_database_issues.sql

-- 1. Check notifications table structure
SELECT 'NOTIFICATIONS TABLE STRUCTURE' as check_type;
SELECT 
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_schema = 'public' 
AND table_name = 'notifications'
ORDER BY ordinal_position;

-- 2. Check if all triggers exist
SELECT 'NOTIFICATION TRIGGERS' as check_type;
SELECT 
    trigger_name,
    event_manipulation,
    event_object_table,
    action_statement
FROM information_schema.triggers 
WHERE trigger_schema = 'public'
AND event_object_table IN ('reposts', 'review_likes', 'discovery_likes', 'review_comments', 'discovery_comments')
ORDER BY event_object_table, trigger_name;

-- 3. Check if RLS policies exist
SELECT 'RLS POLICIES' as check_type;
SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual
FROM pg_policies 
WHERE schemaname = 'public' 
AND tablename = 'notifications';

-- 4. Check if indexes exist
SELECT 'INDEXES' as check_type;
SELECT 
    indexname,
    tablename,
    indexdef
FROM pg_indexes 
WHERE schemaname = 'public' 
AND tablename = 'notifications';

-- 5. Check if functions exist
SELECT 'FUNCTIONS' as check_type;
SELECT 
    routine_name,
    routine_type,
    data_type
FROM information_schema.routines 
WHERE routine_schema = 'public'
AND routine_name IN (
    'handle_repost_notification',
    'handle_review_like_notification',
    'handle_discovery_like_notification',
    'handle_review_comment_notification',
    'handle_discovery_comment_notification',
    'cleanup_expired_notifications'
)
ORDER BY routine_name;

-- 6. Check current notification count
SELECT 'CURRENT DATA' as check_type;
SELECT 
    COUNT(*) as total_notifications,
    COUNT(CASE WHEN is_read = false THEN 1 END) as unread_notifications,
    COUNT(CASE WHEN created_at > NOW() - INTERVAL '1 hour' THEN 1 END) as recent_notifications
FROM notifications;

-- 7. Check device tokens
SELECT 'DEVICE TOKENS' as check_type;
SELECT 
    COUNT(*) as total_device_tokens,
    COUNT(DISTINCT user_id) as unique_users_with_tokens
FROM user_device_tokens;

-- 8. Test trigger function syntax (this will show any syntax errors)
SELECT 'TRIGGER FUNCTION SYNTAX CHECK' as check_type;
DO $$
BEGIN
    -- Test repost notification function
    PERFORM handle_repost_notification();
    RAISE NOTICE '✅ Repost notification function syntax is valid';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '❌ Repost notification function has syntax errors: %', SQLERRM;
END $$;

DO $$
BEGIN
    -- Test review like notification function
    PERFORM handle_review_like_notification();
    RAISE NOTICE '✅ Review like notification function syntax is valid';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '❌ Review like notification function has syntax errors: %', SQLERRM;
END $$;

DO $$
BEGIN
    -- Test discovery like notification function
    PERFORM handle_discovery_like_notification();
    RAISE NOTICE '✅ Discovery like notification function syntax is valid';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '❌ Discovery like notification function has syntax errors: %', SQLERRM;
END $$;

DO $$
BEGIN
    -- Test review comment notification function
    PERFORM handle_review_comment_notification();
    RAISE NOTICE '✅ Review comment notification function syntax is valid';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '❌ Review comment notification function has syntax errors: %', SQLERRM;
END $$;

DO $$
BEGIN
    -- Test discovery comment notification function
    PERFORM handle_discovery_comment_notification();
    RAISE NOTICE '✅ Discovery comment notification function syntax is valid';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '❌ Discovery comment notification function has syntax errors: %', SQLERRM;
END $$;

-- 9. Final verification summary
SELECT 'VERIFICATION SUMMARY' as check_type;
SELECT 
    CASE 
        WHEN EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'notifications')
        THEN '✅ Notifications table exists'
        ELSE '❌ Notifications table missing'
    END as table_status,
    
    CASE 
        WHEN EXISTS (SELECT FROM pg_trigger WHERE tgname = 'repost_notification_trigger')
        THEN '✅ Repost trigger exists'
        ELSE '❌ Repost trigger missing'
    END as repost_trigger_status,
    
    CASE 
        WHEN EXISTS (SELECT FROM pg_trigger WHERE tgname = 'review_like_notification_trigger')
        THEN '✅ Review like trigger exists'
        ELSE '❌ Review like trigger missing'
    END as review_like_trigger_status,
    
    CASE 
        WHEN EXISTS (SELECT FROM pg_trigger WHERE tgname = 'discovery_like_notification_trigger')
        THEN '✅ Discovery like trigger exists'
        ELSE '❌ Discovery like trigger missing'
    END as discovery_like_trigger_status,
    
    CASE 
        WHEN EXISTS (SELECT FROM pg_trigger WHERE tgname = 'review_comment_notification_trigger')
        THEN '✅ Review comment trigger exists'
        ELSE '❌ Review comment trigger missing'
    END as review_comment_trigger_status,
    
    CASE 
        WHEN EXISTS (SELECT FROM pg_trigger WHERE tgname = 'discovery_comment_notification_trigger')
        THEN '✅ Discovery comment trigger exists'
        ELSE '❌ Discovery comment trigger missing'
    END as discovery_comment_trigger_status; 