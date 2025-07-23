-- Test Push Notifications for Your User
-- Run this in your Supabase SQL editor to test push notifications

-- Step 1: Find your user ID
-- Replace 'your-username' with your actual username
SELECT 
    id,
    display_name,
    username,
    created_at
FROM profiles 
WHERE username = 'your-username';  -- ⚠️ REPLACE WITH YOUR USERNAME

-- Step 2: Check if you have device tokens
-- Replace 'YOUR_USER_ID' with the ID from step 1
SELECT 
    id,
    device_token,
    platform,
    created_at,
    updated_at
FROM user_device_tokens 
WHERE user_id = 'YOUR_USER_ID'::UUID;  -- ⚠️ REPLACE WITH YOUR USER ID

-- Step 3: Test local notification (this should work immediately)
-- Replace 'YOUR_USER_ID' with the ID from step 1
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    '🧪 Local Test',
    'This is a local notification test!',
    'test',
    '{"test": "local", "timestamp": "' || NOW()::TEXT || '"}'::jsonb,
    1
);

-- Step 4: Test remote notification (this tests the edge function)
-- Replace 'YOUR_USER_ID' with the ID from step 1
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    '🚀 Remote Test',
    'This is a remote notification test!',
    'test',
    '{"test": "remote", "timestamp": "' || NOW()::TEXT || '"}'::jsonb,
    2
);

-- Step 5: Test different notification types
-- Replace 'YOUR_USER_ID' with the ID from step 1

-- Test like notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    '❤️ New Like',
    'Someone liked your review!',
    'like',
    '{"type": "like", "contentType": "review", "contentId": "test-123", "likerName": "Test User"}'::jsonb,
    3
);

-- Test comment notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    '💬 New Comment',
    'Someone commented on your review!',
    'comment',
    '{"type": "comment", "contentType": "review", "contentId": "test-123", "commenterName": "Test Commenter"}'::jsonb,
    4
);

-- Test follow notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,  -- ⚠️ REPLACE WITH YOUR USER ID
    '👥 New Follower',
    'Someone started following you!',
    'follow',
    '{"type": "follow", "followerName": "Test Follower"}'::jsonb,
    5
);

-- Step 6: Check results
-- Replace 'YOUR_USER_ID' with the ID from step 1
SELECT 
    id,
    type,
    title,
    message,
    is_read,
    created_at
FROM notifications 
WHERE user_id = 'YOUR_USER_ID'::UUID  -- ⚠️ REPLACE WITH YOUR USER ID
ORDER BY created_at DESC
LIMIT 10; 