-- Simple Edge Function Test
-- This will help us verify if the function is being called at all

-- Step 1: Check if the function exists
SELECT 
    routine_name,
    routine_type,
    data_type as return_type
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name = 'send_push_notification';

-- Step 2: Check if user has device tokens
SELECT 
    COUNT(*) as device_token_count
FROM user_device_tokens 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID;

-- Step 3: Test the function with minimal data
SELECT send_push_notification(
    '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
    'Test',
    'Simple test',
    'test',
    '{}'::jsonb,
    1
); 