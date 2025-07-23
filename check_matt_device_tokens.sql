-- Check Device Tokens for Matt Beckstrand (User from Logs)
-- This user is receiving real notifications but has no device tokens

-- Step 1: Check if Matt exists in profiles
SELECT 
    'MATT_PROFILE_CHECK' as check_type,
    id,
    display_name,
    username,
    created_at
FROM profiles 
WHERE id = '467F6FB9-0B2B-428B-ABD7-0FDB436E1988'::UUID;

-- Step 2: Check if Matt has device tokens
SELECT 
    'MATT_DEVICE_TOKENS' as check_type,
    COUNT(*) as token_count,
    CASE 
        WHEN COUNT(*) > 0 THEN '✅ Matt has device tokens'
        ELSE '❌ Matt has no device tokens - this explains the logs!'
    END as status
FROM user_device_tokens 
WHERE user_id = '467F6FB9-0B2B-428B-ABD7-0FDB436E1988'::UUID;

-- Step 3: Check recent notifications for Matt
SELECT 
    'MATT_NOTIFICATIONS' as check_type,
    COUNT(*) as total_notifications,
    COUNT(*) FILTER (WHERE created_at > NOW() - INTERVAL '1 hour') as recent_notifications
FROM notifications 
WHERE user_id = '467F6FB9-0B2B-428B-ABD7-0FDB436E1988'::UUID;

-- Step 4: Show recent notifications for Matt
SELECT 
    'MATT_RECENT_NOTIFICATIONS' as check_type,
    id,
    type,
    title,
    message,
    created_at
FROM notifications 
WHERE user_id = '467F6FB9-0B2B-428B-ABD7-0FDB436E1988'::UUID
ORDER BY created_at DESC
LIMIT 5;

-- Step 5: Compare both users
SELECT 
    'USER_COMPARISON' as check_type,
    p.id,
    p.display_name,
    p.username,
    COUNT(udt.id) as device_token_count,
    CASE 
        WHEN COUNT(udt.id) > 0 THEN '✅ Has tokens'
        ELSE '❌ No tokens'
    END as token_status
FROM profiles p
LEFT JOIN user_device_tokens udt ON p.id = udt.user_id
WHERE p.id IN (
    '97fd881a-4651-4793-a8d3-04d520406143'::UUID,  -- Our test user
    '467F6FB9-0B2B-428B-ABD7-0FDB436E1988'::UUID   -- Matt (from logs)
)
GROUP BY p.id, p.display_name, p.username; 