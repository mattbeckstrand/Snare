-- Check Notification Triggers
-- This will help us understand if the database triggers are working

-- Check if the notification triggers exist
SELECT 
    'Trigger Check' as check_type,
    trigger_name,
    event_manipulation,
    event_object_table,
    action_statement
FROM information_schema.triggers 
WHERE trigger_name LIKE '%notification%' OR trigger_name LIKE '%like%'
ORDER BY trigger_name;

-- Check if the notification functions exist
SELECT 
    'Function Check' as check_type,
    routine_name,
    routine_type
FROM information_schema.routines 
WHERE routine_name LIKE '%notification%' OR routine_name LIKE '%like%'
ORDER BY routine_name;

-- Check recent notifications in the database
SELECT 
    'Recent Notifications' as check_type,
    id,
    user_id,
    type,
    title,
    message,
    is_read,
    created_at
FROM notifications 
ORDER BY created_at DESC 
LIMIT 10;

-- Check if there are any recent likes
SELECT 
    'Recent Review Likes' as check_type,
    id,
    user_id,
    review_id,
    created_at
FROM review_likes 
ORDER BY created_at DESC 
LIMIT 5;

-- Check if there are any recent discovery likes
SELECT 
    'Recent Discovery Likes' as check_type,
    id,
    user_id,
    discovery_id,
    created_at
FROM discovery_likes 
ORDER BY created_at DESC 
LIMIT 5; 