-- Verify Device Token is Saved
-- This will confirm your device token is in the database

-- Check if your device token is saved
SELECT 
    'Device Token Check' as test_name,
    id,
    user_id,
    device_token,
    platform,
    created_at,
    updated_at,
    CASE 
        WHEN device_token = '1f421977c823af98b71665da843244c96e541d04e0d98e914a5d25a57e63d26b' THEN '✅ Your token found!'
        ELSE '❌ Token not found'
    END as status
FROM user_device_tokens 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID;

-- Count total tokens for your user
SELECT 
    'Token Count' as test_name,
    COUNT(*) as total_tokens,
    COUNT(DISTINCT device_token) as unique_tokens
FROM user_device_tokens 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID; 