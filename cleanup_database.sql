-- SNARE DATABASE CLEANUP SCRIPT
-- This script removes unnecessary tables that are not used in the current implementation

-- First, let's see what tables currently exist
SELECT 'Current tables in database:' as info;
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'public' 
ORDER BY table_name;

-- Tables to KEEP (core functionality):
-- - profiles
-- - music_platforms  
-- - platform_connections
-- - songs
-- - listening_history
-- - user_favorites
-- - friends
-- - conversations
-- - direct_messages

-- Tables to REMOVE (not implemented in current app):
-- - communities
-- - community_members
-- - community_messages
-- - artist_discussions
-- - discussion_comments
-- - discussion_likes
-- - listening_history_comments
-- - listening_history_likes
-- - generated_playlists
-- - profile_sections
-- - user_listening_stats
-- - favorite_songs (if exists - replaced by user_favorites)
-- - favorite_albums (if exists - replaced by user_favorites)
-- - favorite_artists (if exists - replaced by user_favorites)

-- =====================================================
-- REMOVE UNNECESSARY TABLES
-- =====================================================

-- Remove community-related tables
DROP TABLE IF EXISTS community_messages CASCADE;
DROP TABLE IF EXISTS community_members CASCADE;
DROP TABLE IF EXISTS communities CASCADE;

-- Remove discussion-related tables
DROP TABLE IF EXISTS discussion_likes CASCADE;
DROP TABLE IF EXISTS discussion_comments CASCADE;
DROP TABLE IF EXISTS artist_discussions CASCADE;

-- Remove listening history related tables
DROP TABLE IF EXISTS listening_history_likes CASCADE;
DROP TABLE IF EXISTS listening_history_comments CASCADE;

-- Remove other unused tables
DROP TABLE IF EXISTS generated_playlists CASCADE;
DROP TABLE IF EXISTS profile_sections CASCADE;
DROP TABLE IF EXISTS user_listening_stats CASCADE;

-- Remove old favorites tables (if they exist) - replaced by unified user_favorites
DROP TABLE IF EXISTS favorite_songs CASCADE;
DROP TABLE IF EXISTS favorite_albums CASCADE;
DROP TABLE IF EXISTS favorite_artists CASCADE;

-- =====================================================
-- CLEAN UP RELATED FUNCTIONS AND TRIGGERS
-- =====================================================

-- Remove community-related functions
DROP FUNCTION IF EXISTS update_community_member_count() CASCADE;

-- Remove community-related triggers
DROP TRIGGER IF EXISTS update_member_count_insert ON community_members;
DROP TRIGGER IF EXISTS update_member_count_delete ON community_members;

-- =====================================================
-- VERIFY CLEANUP
-- =====================================================

SELECT 'Tables after cleanup:' as info;
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'public' 
ORDER BY table_name;

-- Show remaining functions
SELECT 'Remaining functions:' as info;
SELECT routine_name 
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_type = 'FUNCTION'
ORDER BY routine_name;

-- Show remaining triggers
SELECT 'Remaining triggers:' as info;
SELECT trigger_name, event_object_table
FROM information_schema.triggers 
WHERE trigger_schema = 'public'
ORDER BY event_object_table, trigger_name;

-- =====================================================
-- FINAL STATUS
-- =====================================================

SELECT 'Database cleanup completed!' as status;

-- Expected remaining tables:
-- - profiles
-- - music_platforms
-- - platform_connections  
-- - songs
-- - listening_history
-- - user_favorites
-- - friends
-- - conversations
-- - direct_messages

-- Expected remaining functions:
-- - update_last_message_id
-- - update_platform_connection_timestamp
-- - handle_new_user

-- Expected remaining triggers:
-- - update_conversation_last_message (on direct_messages)
-- - update_platform_connection_timestamp_trigger (on platform_connections)
-- - on_auth_user_created (on auth.users) 