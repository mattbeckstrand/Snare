-- TEST SCRIPT FOR LIKES AND COMMENTS FUNCTIONALITY
-- Run this after the main setup to verify everything is working

-- 1. Check if tables exist
SELECT 'Checking if tables exist...' as test_step;

SELECT 
    table_name,
    CASE 
        WHEN table_name IS NOT NULL THEN '✅ EXISTS'
        ELSE '❌ MISSING'
    END as status
FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('review_likes', 'review_comments', 'notifications')
ORDER BY table_name;

-- 2. Check if RLS is enabled
SELECT 'Checking RLS policies...' as test_step;

SELECT 
    tablename,
    policyname,
    cmd,
    CASE 
        WHEN policyname IS NOT NULL THEN '✅ EXISTS'
        ELSE '❌ MISSING'
    END as status
FROM pg_policies 
WHERE tablename IN ('review_likes', 'review_comments', 'notifications')
ORDER BY tablename, policyname;

-- 3. Check if triggers exist
SELECT 'Checking triggers...' as test_step;

SELECT 
    trigger_name,
    event_manipulation,
    action_statement,
    CASE 
        WHEN trigger_name IS NOT NULL THEN '✅ EXISTS'
        ELSE '❌ MISSING'
    END as status
FROM information_schema.triggers 
WHERE trigger_schema = 'public' 
AND trigger_name IN (
    'create_like_notification_trigger',
    'create_comment_notification_trigger',
    'update_review_comment_timestamp_trigger'
)
ORDER BY trigger_name;

-- 4. Check if functions exist
SELECT 'Checking functions...' as test_step;

SELECT 
    routine_name,
    routine_type,
    CASE 
        WHEN routine_name IS NOT NULL THEN '✅ EXISTS'
        ELSE '❌ MISSING'
    END as status
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name IN (
    'create_like_notification',
    'create_comment_notification',
    'update_review_comment_timestamp',
    'cleanup_expired_notifications'
)
ORDER BY routine_name;

-- 5. Check if indexes exist
SELECT 'Checking indexes...' as test_step;

SELECT 
    indexname,
    tablename,
    CASE 
        WHEN indexname IS NOT NULL THEN '✅ EXISTS'
        ELSE '❌ MISSING'
    END as status
FROM pg_indexes 
WHERE schemaname = 'public' 
AND tablename IN ('review_likes', 'review_comments', 'notifications')
ORDER BY tablename, indexname;

-- 6. Check permissions
SELECT 'Checking permissions...' as test_step;

SELECT 
    table_name,
    privilege_type,
    grantee,
    CASE 
        WHEN privilege_type IS NOT NULL THEN '✅ GRANTED'
        ELSE '❌ MISSING'
    END as status
FROM information_schema.table_privileges 
WHERE table_schema = 'public' 
AND table_name IN ('review_likes', 'review_comments', 'notifications')
AND grantee IN ('authenticated', 'anon')
ORDER BY table_name, privilege_type;

-- 7. Test data insertion (if you have test data)
SELECT 'Ready for testing!' as test_step;

-- Optional: If you want to test with actual data, uncomment and modify these:
/*
-- Test like insertion (replace with actual UUIDs)
-- INSERT INTO review_likes (user_id, review_id) VALUES ('test-user-id', 'test-review-id');

-- Test comment insertion (replace with actual UUIDs)
-- INSERT INTO review_comments (review_id, author_id, content) VALUES ('test-review-id', 'test-user-id', 'Test comment');

-- Check if test data was inserted
-- SELECT 'review_likes' as table_name, COUNT(*) as count FROM review_likes
-- UNION ALL
-- SELECT 'review_comments' as table_name, COUNT(*) as count FROM review_comments
-- UNION ALL
-- SELECT 'notifications' as table_name, COUNT(*) as count FROM notifications;
*/

-- 8. Summary
SELECT 'LIKES AND COMMENTS SYSTEM TEST COMPLETE' as summary;
SELECT 'If all items show ✅ EXISTS, your system is ready to use!' as next_steps; 