-- Cleanup script for old notifications without proper likerId/commenterId data
-- This script removes notifications that were created before the likerId/commenterId fields were properly set

-- First, let's see what we're dealing with
SELECT 
    type,
    COUNT(*) as count,
    COUNT(CASE WHEN data->>'liker_id' IS NULL AND type = 'like' THEN 1 END) as likes_without_liker_id,
    COUNT(CASE WHEN data->>'commenter_id' IS NULL AND type = 'comment' THEN 1 END) as comments_without_commenter_id
FROM notifications 
WHERE type IN ('like', 'comment')
GROUP BY type;

-- Delete like notifications that don't have liker_id set
-- (These are likely old notifications from before the field was properly populated)
DELETE FROM notifications 
WHERE type = 'like' 
AND (data->>'liker_id' IS NULL OR data->>'liker_id' = '');

-- Delete comment notifications that don't have commenter_id set
-- (These are likely old notifications from before the field was properly populated)
DELETE FROM notifications 
WHERE type = 'comment' 
AND (data->>'commenter_id' IS NULL OR data->>'commenter_id' = '');

-- Show the results after cleanup
SELECT 
    type,
    COUNT(*) as remaining_count
FROM notifications 
WHERE type IN ('like', 'comment')
GROUP BY type;

-- Optional: Also clean up any notifications where the user is liking/commenting on their own content
-- This is a more aggressive cleanup that removes notifications where liker_id/commenter_id matches the notification recipient
-- Uncomment the following lines if you want to run this cleanup:

/*
DELETE FROM notifications 
WHERE type = 'like' 
AND data->>'liker_id' = user_id;

DELETE FROM notifications 
WHERE type = 'comment' 
AND data->>'commenter_id' = user_id;
*/ 