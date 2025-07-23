-- Direct Edge Function Test
-- This bypasses the database function and calls the edge function directly

-- Step 1: Check if the user has device tokens
SELECT 
    p.display_name,
    p.username,
    COUNT(udt.device_token) as token_count,
    array_agg(LEFT(udt.device_token, 20) || '...') as token_previews
FROM profiles p
JOIN user_device_tokens udt ON p.id = udt.user_id
WHERE p.id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID
GROUP BY p.id, p.display_name, p.username;

-- Step 2: Test the database function (this should now work)
SELECT send_push_notification(
    '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
    'Direct Test',
    'Testing direct edge function call',
    'test',
    jsonb_build_object('test', 'direct_call', 'timestamp', NOW()::TEXT),
    1
);

-- Step 3: Check if we can make HTTP requests
-- This will help us determine if the HTTP extension is available
SELECT 
    CASE 
        WHEN EXISTS (
            SELECT 1 FROM pg_extension WHERE extname = 'http'
        ) THEN '✅ HTTP extension is available'
        ELSE '❌ HTTP extension is not available'
    END as http_extension_status; 