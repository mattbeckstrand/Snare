-- Test Notification Trigger
-- This will manually test if the notification trigger is working

-- First, let's find a discovery that belongs to another user
SELECT 
    'Available Discoveries from Others' as check_type,
    d.id as discovery_id,
    d.user_id as owner_id,
    d.title,
    p.display_name as owner_name
FROM discoveries d
JOIN profiles p ON d.user_id = p.id
WHERE d.user_id != '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID
ORDER BY d.created_at DESC 
LIMIT 5;

-- Now let's manually insert a like to test the trigger
-- (Replace DISCOVERY_ID with an actual discovery ID from above)
-- This will help us see if the trigger is working

-- Example (uncomment and replace with actual discovery ID):
-- INSERT INTO discovery_likes (user_id, discovery_id) 
-- VALUES ('8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID, 'DISCOVERY_ID_HERE'::UUID);

-- Check if any notifications were created after the like
SELECT 
    'Notifications After Like' as check_type,
    id,
    user_id,
    type,
    title,
    message,
    created_at
FROM notifications 
WHERE created_at > NOW() - INTERVAL '5 minutes'
ORDER BY created_at DESC; 