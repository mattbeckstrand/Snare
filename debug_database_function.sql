-- Debug Database Function
-- Let's see what's happening with the send_push_notification function

-- Step 1: Check if the function exists
SELECT 
    'Function Check' as check_type,
    routine_name,
    routine_type,
    data_type as return_type
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name = 'send_push_notification';

-- Step 2: Check if you have device tokens
-- Replace 'YOUR_USER_ID' with your actual user ID
SELECT 
    'Device Token Check' as check_type,
    COUNT(*) as token_count,
    array_agg(device_token) as tokens
FROM user_device_tokens 
WHERE user_id = 'YOUR_USER_ID'::UUID;  -- ⚠️ REPLACE WITH YOUR USER ID

-- Step 3: Test the function with a simple call
-- Replace 'YOUR_USER_ID' with your actual user ID
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    'Debug Test',
    'Testing database function',
    'debug',
    '{}'::jsonb,
    1
);

-- Step 4: Check if the function is actually calling the edge function
-- The function should return a JSON object with details
-- If it's not calling the edge function, it will just return a success message 