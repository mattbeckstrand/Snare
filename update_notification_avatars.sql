-- Update existing notifications to include avatar URLs
-- This script fetches the avatar URLs from the profiles table and updates the notification data

-- First, let's see what we're working with
SELECT 
    type,
    COUNT(*) as total_count,
    COUNT(CASE WHEN data->>'liker_avatar_url' IS NULL AND type = 'like' THEN 1 END) as likes_without_avatar,
    COUNT(CASE WHEN data->>'commenter_avatar_url' IS NULL AND type = 'comment' THEN 1 END) as comments_without_avatar
FROM notifications 
WHERE type IN ('like', 'comment')
GROUP BY type;

-- Update like notifications to include liker avatar URLs
UPDATE notifications 
SET data = jsonb_set(
    data, 
    '{liker_avatar_url}', 
    (SELECT to_jsonb(profiles.avatar_url) 
     FROM profiles 
     WHERE profiles.id = data->>'liker_id'
     LIMIT 1)
)
WHERE type = 'like' 
AND data->>'liker_id' IS NOT NULL 
AND data->>'liker_avatar_url' IS NULL;

-- Update comment notifications to include commenter avatar URLs
UPDATE notifications 
SET data = jsonb_set(
    data, 
    '{commenter_avatar_url}', 
    (SELECT to_jsonb(profiles.avatar_url) 
     FROM profiles 
     WHERE profiles.id = data->>'commenter_id'
     LIMIT 1)
)
WHERE type = 'comment' 
AND data->>'commenter_id' IS NOT NULL 
AND data->>'commenter_avatar_url' IS NULL;

-- Show the results after update
SELECT 
    type,
    COUNT(*) as total_count,
    COUNT(CASE WHEN data->>'liker_avatar_url' IS NOT NULL AND type = 'like' THEN 1 END) as likes_with_avatar,
    COUNT(CASE WHEN data->>'commenter_avatar_url' IS NOT NULL AND type = 'comment' THEN 1 END) as comments_with_avatar
FROM notifications 
WHERE type IN ('like', 'comment')
GROUP BY type;

-- Show some sample updated notifications
SELECT 
    id,
    type,
    data->>'liker_name' as liker_name,
    data->>'liker_avatar_url' as liker_avatar_url,
    data->>'commenter_name' as commenter_name,
    data->>'commenter_avatar_url' as commenter_avatar_url
FROM notifications 
WHERE type IN ('like', 'comment')
LIMIT 5; 