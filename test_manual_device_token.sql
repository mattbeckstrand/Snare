-- Test script to check device tokens for a specific user
-- Replace 'YOUR_USER_ID' with an actual user ID from your auth.users table

-- First, let's see if we have any users
SELECT id, email, created_at 
FROM auth.users 
LIMIT 5;

-- Then check device tokens for a specific user (replace with actual user ID)
-- SELECT * FROM user_device_tokens WHERE user_id = 'YOUR_USER_ID';

-- Check all device tokens
SELECT 
    user_id,
    device_token,
    created_at,
    updated_at
FROM user_device_tokens 
ORDER BY created_at DESC 
LIMIT 10;
