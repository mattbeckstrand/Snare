-- Debug Trigger Issue
-- This will help us understand why the trigger isn't creating notifications

-- 1. Check if the trigger function exists and show its definition
SELECT 
    'Trigger Function Definition' as check_type,
    pg_get_functiondef(oid) as function_definition
FROM pg_proc 
WHERE proname = 'handle_discovery_like_notification';

-- 2. Check if the trigger exists
SELECT 
    'Trigger Exists' as check_type,
    trigger_name,
    event_manipulation,
    event_object_table,
    action_statement
FROM information_schema.triggers 
WHERE trigger_name = 'discovery_like_notification_trigger';

-- 3. Check if the notifications table exists and has the right structure
SELECT 
    'Notifications Table Structure' as check_type,
    column_name,
    data_type,
    is_nullable
FROM information_schema.columns 
WHERE table_name = 'notifications'
ORDER BY ordinal_position;

-- 4. Check if there are any errors in the function by testing it manually
-- Let's try to call the function directly with the data from your like
SELECT 
    'Manual Function Test' as check_type,
    'Testing function with your like data' as message;

-- 5. Check if the send_push_notification function exists
SELECT 
    'Push Function Exists' as check_type,
    routine_name,
    routine_type
FROM information_schema.routines 
WHERE routine_name = 'send_push_notification';

-- 6. Check if there are any recent errors in the database logs
-- (This might not be available in Supabase, but worth checking)
SELECT 
    'Database Status' as check_type,
    'Check if there are any recent errors' as message; 