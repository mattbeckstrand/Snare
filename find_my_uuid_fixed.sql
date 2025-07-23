-- Find My UUID (Fixed)
-- This will help you find your user ID and send a push notification

-- Step 1: Find your user account by email
SELECT 
    'Finding your account' as step,
    u.id,
    u.email,
    p.display_name,
    p.username
FROM auth.users u
LEFT JOIN profiles p ON u.id = p.id
WHERE u.email = 'jackqcook@gmail.com';

-- Step 2: Check if you have device tokens registered
SELECT 
    'Checking device tokens' as step,
    COUNT(*) as token_count,
    MIN(created_at) as oldest_token,
    MAX(created_at) as newest_token
FROM user_device_tokens 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID;

-- Step 3: Send test push notification to your account
SELECT 
    'Sending test notification' as step,
    send_push_notification(
        '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
        '🎵 Snare Test',
        'This is a test push notification sent directly to your account!',
        'follow',
        jsonb_build_object('test', true, 'direct', true, 'timestamp', NOW()::TEXT),
        1
    ) as result; 