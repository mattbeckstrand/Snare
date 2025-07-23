-- Test Edge Function with Debug Logging
-- This will trigger the edge function and show us what environment variables are available

-- First, let's find a user with device tokens
SELECT 
    p.id,
    p.display_name,
    p.username,
    COUNT(udt.device_token) as token_count
FROM profiles p
JOIN user_device_tokens udt ON p.id = udt.user_id
GROUP BY p.id, p.display_name, p.username
HAVING COUNT(udt.device_token) > 0
ORDER BY token_count DESC
LIMIT 1;

-- Now test the push notification function with the first user who has tokens
-- Replace 'USER_ID_FROM_ABOVE' with the actual user ID from the query above
SELECT send_push_notification(
    '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,  -- ⚠️ REPLACE WITH ACTUAL USER ID
    '🔧 Debug Test',
    'Testing environment variables in edge function',
    'debug',
    jsonb_build_object('test', 'environment_variables', 'timestamp', NOW()::TEXT),
    1
);

-- Check the edge function logs after running this
-- Go to Supabase Dashboard → Edge Functions → send-push-notification → Logs 