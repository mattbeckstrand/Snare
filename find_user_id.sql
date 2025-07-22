-- Find Your User ID for Push Notification Testing
-- Run this in your Supabase SQL editor

-- Option 1: List all users (if you have admin access)
SELECT 
    id,
    username,
    display_name,
    name,
    created_at
FROM profiles 
ORDER BY created_at DESC
LIMIT 10;

-- Option 2: If you know your username, search by username
-- Replace 'your-username' with your actual username
-- SELECT 
--     id,
--     username,
--     display_name,
--     name,
--     created_at
-- FROM profiles 
-- WHERE username ILIKE '%your-username%';  -- ⚠️ REPLACE WITH YOUR USERNAME

-- Option 3: If you know part of your display name, search by display name
-- Replace 'your-name' with part of your display name
-- SELECT 
--     id,
--     username,
--     display_name,
--     name,
--     created_at
-- FROM profiles 
-- WHERE display_name ILIKE '%your-name%' OR name ILIKE '%your-name%';  -- ⚠️ REPLACE WITH YOUR NAME

-- Option 4: Check if you have device tokens registered (this will show your user ID)
SELECT 
    udt.user_id,
    p.username,
    p.display_name,
    udt.device_token,
    udt.created_at
FROM user_device_tokens udt
JOIN profiles p ON udt.user_id = p.id
ORDER BY udt.created_at DESC; 