-- Debug Database Function Error
-- This will help identify what's causing the 500 error

-- Step 1: Check if the function exists and show its definition
SELECT 
    'Function Definition' as check_type,
    pg_get_functiondef(oid) as function_definition
FROM pg_proc 
WHERE proname = 'send_push_notification';

-- Step 2: Test the device token retrieval part only
-- This will isolate if the issue is with getting device tokens
SELECT 
    'Device Token Test' as check_type,
    array_agg(device_token) as device_tokens,
    array_length(array_agg(device_token), 1) as token_count
FROM get_user_device_tokens('YOUR_USER_ID'::UUID);

-- Step 3: Test HTTP extension with a simple request
SELECT 
    'HTTP Extension Test' as check_type,
    status,
    content::text as response
FROM http((
    'GET', 
    'https://httpbin.org/get', 
    ARRAY[]::http_header[], 
    '', 
    ''
))
LIMIT 1;

-- Step 4: Test JSONB build (this might be the issue)
SELECT 
    'JSONB Test' as check_type,
    jsonb_build_object(
        'userId', 'test-user-id',
        'title', 'Test Title',
        'body', 'Test Body',
        'type', 'test',
        'data', '{}'::jsonb,
        'badge', 1
    ) as test_jsonb; 