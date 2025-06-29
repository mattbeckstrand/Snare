-- SAFE SNARE DATABASE CLEANUP SCRIPT
-- This script safely removes unnecessary tables by first checking what exists

-- =====================================================
-- STEP 1: INVENTORY CURRENT DATABASE
-- =====================================================

-- Show all current tables
SELECT '=== CURRENT TABLES ===' as section;
SELECT table_name, 
       CASE 
         WHEN table_name IN ('profiles', 'music_platforms', 'platform_connections', 'songs', 'listening_history', 'user_favorites', 'friends', 'conversations', 'direct_messages') 
         THEN 'KEEP' 
         ELSE 'REMOVE' 
       END as action
FROM information_schema.tables 
WHERE table_schema = 'public' 
ORDER BY action, table_name;

-- Show all current functions
SELECT '=== CURRENT FUNCTIONS ===' as section;
SELECT routine_name, routine_type
FROM information_schema.routines 
WHERE routine_schema = 'public' 
ORDER BY routine_name;

-- Show all current triggers
SELECT '=== CURRENT TRIGGERS ===' as section;
SELECT trigger_name, event_object_table, event_manipulation
FROM information_schema.triggers 
WHERE trigger_schema = 'public'
ORDER BY event_object_table, trigger_name;

-- =====================================================
-- STEP 2: SAFE REMOVAL WITH CHECKS
-- =====================================================

-- Remove community-related tables (only if they exist)
DO $$
BEGIN
    -- Communities
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'communities') THEN
        DROP TABLE communities CASCADE;
        RAISE NOTICE 'Removed table: communities';
    ELSE
        RAISE NOTICE 'Table communities does not exist - skipping';
    END IF;
    
    -- Community members
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'community_members') THEN
        DROP TABLE community_members CASCADE;
        RAISE NOTICE 'Removed table: community_members';
    ELSE
        RAISE NOTICE 'Table community_members does not exist - skipping';
    END IF;
    
    -- Community messages
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'community_messages') THEN
        DROP TABLE community_messages CASCADE;
        RAISE NOTICE 'Removed table: community_messages';
    ELSE
        RAISE NOTICE 'Table community_messages does not exist - skipping';
    END IF;
    
    -- Artist discussions
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'artist_discussions') THEN
        DROP TABLE artist_discussions CASCADE;
        RAISE NOTICE 'Removed table: artist_discussions';
    ELSE
        RAISE NOTICE 'Table artist_discussions does not exist - skipping';
    END IF;
    
    -- Discussion comments
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'discussion_comments') THEN
        DROP TABLE discussion_comments CASCADE;
        RAISE NOTICE 'Removed table: discussion_comments';
    ELSE
        RAISE NOTICE 'Table discussion_comments does not exist - skipping';
    END IF;
    
    -- Discussion likes
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'discussion_likes') THEN
        DROP TABLE discussion_likes CASCADE;
        RAISE NOTICE 'Removed table: discussion_likes';
    ELSE
        RAISE NOTICE 'Table discussion_likes does not exist - skipping';
    END IF;
    
    -- Listening history comments
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'listening_history_comments') THEN
        DROP TABLE listening_history_comments CASCADE;
        RAISE NOTICE 'Removed table: listening_history_comments';
    ELSE
        RAISE NOTICE 'Table listening_history_comments does not exist - skipping';
    END IF;
    
    -- Listening history likes
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'listening_history_likes') THEN
        DROP TABLE listening_history_likes CASCADE;
        RAISE NOTICE 'Removed table: listening_history_likes';
    ELSE
        RAISE NOTICE 'Table listening_history_likes does not exist - skipping';
    END IF;
    
    -- Generated playlists
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'generated_playlists') THEN
        DROP TABLE generated_playlists CASCADE;
        RAISE NOTICE 'Removed table: generated_playlists';
    ELSE
        RAISE NOTICE 'Table generated_playlists does not exist - skipping';
    END IF;
    
    -- Profile sections
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'profile_sections') THEN
        DROP TABLE profile_sections CASCADE;
        RAISE NOTICE 'Removed table: profile_sections';
    ELSE
        RAISE NOTICE 'Table profile_sections does not exist - skipping';
    END IF;
    
    -- User listening stats
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'user_listening_stats') THEN
        DROP TABLE user_listening_stats CASCADE;
        RAISE NOTICE 'Removed table: user_listening_stats';
    ELSE
        RAISE NOTICE 'Table user_listening_stats does not exist - skipping';
    END IF;
    
    -- Old favorites tables (replaced by unified user_favorites)
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'favorite_songs') THEN
        DROP TABLE favorite_songs CASCADE;
        RAISE NOTICE 'Removed table: favorite_songs (replaced by user_favorites)';
    ELSE
        RAISE NOTICE 'Table favorite_songs does not exist - skipping';
    END IF;
    
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'favorite_albums') THEN
        DROP TABLE favorite_albums CASCADE;
        RAISE NOTICE 'Removed table: favorite_albums (replaced by user_favorites)';
    ELSE
        RAISE NOTICE 'Table favorite_albums does not exist - skipping';
    END IF;
    
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'favorite_artists') THEN
        DROP TABLE favorite_artists CASCADE;
        RAISE NOTICE 'Removed table: favorite_artists (replaced by user_favorites)';
    ELSE
        RAISE NOTICE 'Table favorite_artists does not exist - skipping';
    END IF;
    
END $$;

-- =====================================================
-- STEP 3: VERIFY CLEANUP RESULTS
-- =====================================================

-- Show remaining tables
SELECT '=== REMAINING TABLES ===' as section;
SELECT table_name, 
       CASE 
         WHEN table_name IN ('profiles', 'music_platforms', 'platform_connections', 'songs', 'listening_history', 'user_favorites', 'friends', 'conversations', 'direct_messages') 
         THEN '✅ CORE TABLE' 
         ELSE '❓ UNEXPECTED TABLE' 
       END as status
FROM information_schema.tables 
WHERE table_schema = 'public' 
ORDER BY table_name;

-- Show remaining functions
SELECT '=== REMAINING FUNCTIONS ===' as section;
SELECT routine_name, 
       CASE 
         WHEN routine_name IN ('update_last_message_id', 'update_platform_connection_timestamp', 'handle_new_user') 
         THEN '✅ CORE FUNCTION' 
         ELSE '❓ UNEXPECTED FUNCTION' 
       END as status
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_type = 'FUNCTION'
ORDER BY routine_name;

-- Show remaining triggers
SELECT '=== REMAINING TRIGGERS ===' as section;
SELECT trigger_name, event_object_table,
       CASE 
         WHEN trigger_name IN ('update_conversation_last_message', 'update_platform_connection_timestamp_trigger', 'on_auth_user_created') 
         THEN '✅ CORE TRIGGER' 
         ELSE '❓ UNEXPECTED TRIGGER' 
       END as status
FROM information_schema.triggers 
WHERE trigger_schema = 'public'
ORDER BY event_object_table, trigger_name;

-- =====================================================
-- STEP 4: FINAL SUMMARY
-- =====================================================

SELECT '=== CLEANUP SUMMARY ===' as section;

-- Count tables
SELECT 
    COUNT(*) as total_tables,
    COUNT(CASE WHEN table_name IN ('profiles', 'music_platforms', 'platform_connections', 'songs', 'listening_history', 'user_favorites', 'friends', 'conversations', 'direct_messages') THEN 1 END) as core_tables,
    COUNT(CASE WHEN table_name NOT IN ('profiles', 'music_platforms', 'platform_connections', 'songs', 'listening_history', 'user_favorites', 'friends', 'conversations', 'direct_messages') THEN 1 END) as unexpected_tables
FROM information_schema.tables 
WHERE table_schema = 'public';

SELECT 'Database cleanup completed successfully!' as status;
SELECT 'Expected core tables: profiles, music_platforms, platform_connections, songs, listening_history, user_favorites, friends, conversations, direct_messages' as info;

-- List of core tables in dependency order for truncation
-- Note: 'profiles' is last because other tables depend on it.
DO $$
DECLARE
    core_tables TEXT[] := ARRAY['direct_messages', 'conversations', 'user_relationships', 'listening_history', 'songs', 'platform_connections', 'profiles'];
    table_name TEXT;
    table_count INT;
BEGIN
    -- Verify all core tables exist
    SELECT count(*)
    INTO table_count
    FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = ANY(core_tables);

    IF table_count <> array_length(core_tables, 1) THEN
        RAISE EXCEPTION 'One or more core tables are missing. Aborting cleanup.';
    END IF;

    RAISE NOTICE 'All core tables found. Proceeding with truncation...';

    -- Truncate tables
    FOREACH table_name IN ARRAY core_tables
    LOOP
        RAISE NOTICE 'Truncating table: %', table_name;
        EXECUTE 'TRUNCATE TABLE public.' || quote_ident(table_name) || ' RESTART IDENTITY CASCADE';
    END LOOP;

    RAISE NOTICE 'All core tables have been truncated successfully.';
END $$; 