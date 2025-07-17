-- Fix Notification Avatars Script
-- This script updates existing notifications to include avatar URLs

-- Update existing like notifications to include avatar URLs
UPDATE public.notifications 
SET data = jsonb_set(
    data, 
    '{likerAvatarUrl}', 
    (SELECT to_jsonb(profiles.avatar_url) 
     FROM public.profiles 
     WHERE profiles.id = (data->>'likerId')::uuid
     LIMIT 1)
)
WHERE type = 'like' 
AND data->>'likerId' IS NOT NULL 
AND data->>'likerAvatarUrl' IS NULL;

-- Update existing comment notifications to include avatar URLs
UPDATE public.notifications 
SET data = jsonb_set(
    data, 
    '{commenterAvatarUrl}', 
    (SELECT to_jsonb(profiles.avatar_url) 
     FROM public.profiles 
     WHERE profiles.id = (data->>'commenterId')::uuid
     LIMIT 1)
)
WHERE type = 'comment' 
AND data->>'commenterId' IS NOT NULL 
AND data->>'commenterAvatarUrl' IS NULL;

-- Update existing follow notifications to include avatar URLs
UPDATE public.notifications 
SET data = jsonb_set(
    data, 
    '{followerAvatarUrl}', 
    (SELECT to_jsonb(profiles.avatar_url) 
     FROM public.profiles 
     WHERE profiles.id = (data->>'followerId')::uuid
     LIMIT 1)
)
WHERE type = 'follow' 
AND data->>'followerId' IS NOT NULL 
AND data->>'followerAvatarUrl' IS NULL;

-- Show results
SELECT 
    type,
    COUNT(*) as total_count,
    COUNT(CASE WHEN data->>'likerAvatarUrl' IS NOT NULL AND type = 'like' THEN 1 END) as likes_with_avatar,
    COUNT(CASE WHEN data->>'commenterAvatarUrl' IS NOT NULL AND type = 'comment' THEN 1 END) as comments_with_avatar,
    COUNT(CASE WHEN data->>'followerAvatarUrl' IS NOT NULL AND type = 'follow' THEN 1 END) as follows_with_avatar
FROM public.notifications 
WHERE type IN ('like', 'comment', 'follow')
GROUP BY type;

-- Success message
SELECT 'Notification avatars updated successfully!' as status; 