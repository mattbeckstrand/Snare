-- Comprehensive Notification Cleanup and Update Script
-- This script will:
-- 1. Remove old notifications without proper likerId/commenterId
-- 2. Update existing notifications with avatar URLs
-- 3. Remove self-likes/self-comments

-- Step 1: Show current state
SELECT 'CURRENT STATE' as step;
SELECT 
    type,
    COUNT(*) as total_count,
    COUNT(CASE WHEN data->>'liker_id' IS NULL AND type = 'like' THEN 1 END) as likes_without_liker_id,
    COUNT(CASE WHEN data->>'commenter_id' IS NULL AND type = 'comment' THEN 1 END) as comments_without_commenter_id,
    COUNT(CASE WHEN data->>'liker_avatar_url' IS NULL AND type = 'like' THEN 1 END) as likes_without_avatar,
    COUNT(CASE WHEN data->>'commenter_avatar_url' IS NULL AND type = 'comment' THEN 1 END) as comments_without_avatar
FROM notifications 
WHERE type IN ('like', 'comment')
GROUP BY type;

-- Step 2: Remove notifications without proper IDs (old notifications)
SELECT 'REMOVING OLD NOTIFICATIONS' as step;
DELETE FROM notifications 
WHERE type = 'like' 
AND (data->>'liker_id' IS NULL OR data->>'liker_id' = '');

DELETE FROM notifications 
WHERE type = 'comment' 
AND (data->>'commenter_id' IS NULL OR data->>'commenter_id' = '');

-- Step 3: Update like notifications with avatar URLs
SELECT 'UPDATING LIKE AVATARS' as step;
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

-- Step 4: Update comment notifications with avatar URLs
SELECT 'UPDATING COMMENT AVATARS' as step;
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

-- Step 5: Remove self-likes (where liker_id = user_id)
SELECT 'REMOVING SELF-LIKES' as step;
DELETE FROM notifications 
WHERE type = 'like' 
AND data->>'liker_id' = user_id;

-- Step 6: Remove self-comments (where commenter_id = user_id)
SELECT 'REMOVING SELF-COMMENTS' as step;
DELETE FROM notifications 
WHERE type = 'comment' 
AND data->>'commenter_id' = user_id;

-- Step 7: Show final state
SELECT 'FINAL STATE' as step;
SELECT 
    type,
    COUNT(*) as total_count,
    COUNT(CASE WHEN data->>'liker_avatar_url' IS NOT NULL AND type = 'like' THEN 1 END) as likes_with_avatar,
    COUNT(CASE WHEN data->>'commenter_avatar_url' IS NOT NULL AND type = 'comment' THEN 1 END) as comments_with_avatar
FROM notifications 
WHERE type IN ('like', 'comment')
GROUP BY type;

-- Step 8: Show sample updated notifications
SELECT 'SAMPLE UPDATED NOTIFICATIONS' as step;
SELECT 
    id,
    type,
    data->>'liker_name' as liker_name,
    data->>'liker_avatar_url' as liker_avatar_url,
    data->>'commenter_name' as commenter_name,
    data->>'commenter_avatar_url' as commenter_avatar_url,
    created_at
FROM notifications 
WHERE type IN ('like', 'comment')
ORDER BY created_at DESC
LIMIT 10; 