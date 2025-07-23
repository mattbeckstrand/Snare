-- Test Like Functionality
-- This will help us verify if the like system is working

-- Step 1: Check if we have any reviews to like
SELECT 
    'Available Reviews' as check_type,
    id,
    user_id,
    title,
    created_at
FROM reviews 
ORDER BY created_at DESC 
LIMIT 5;

-- Step 2: Check if we have any discoveries to like
SELECT 
    'Available Discoveries' as check_type,
    id,
    user_id,
    title,
    created_at
FROM discoveries 
ORDER BY created_at DESC 
LIMIT 5;

-- Step 3: Check current user's likes
SELECT 
    'Your Current Likes' as check_type,
    'review_likes' as table_name,
    review_id,
    created_at
FROM review_likes 
WHERE user_id = '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID
UNION ALL
SELECT 
    'Your Current Likes' as check_type,
    'discovery_likes' as table_name,
    discovery_id,
    created_at
FROM discovery_likes 
WHERE user_id = '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID;

-- Step 4: Check if there are any other users to test with
SELECT 
    'Other Users' as check_type,
    id,
    display_name,
    username,
    created_at
FROM profiles 
WHERE id != '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID
ORDER BY created_at DESC 
LIMIT 5; 