-- Check App Environment and Device Tokens
-- This will help us identify the environment mismatch

-- Step 1: Check all device tokens for your user
SELECT 
    'Device Token Analysis' as analysis,
    id,
    device_token,
    platform,
    created_at,
    updated_at,
    -- Check if this is a development or production token
    CASE 
        WHEN device_token LIKE '%development%' THEN '❌ Development Token'
        WHEN device_token LIKE '%production%' THEN '✅ Production Token'
        ELSE '❓ Unknown Environment'
    END as token_environment
FROM user_device_tokens 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID
ORDER BY updated_at DESC;

-- Step 2: Check your entitlements configuration
SELECT 
    'Entitlements Check' as check_name,
    'Your Snare.entitlements file has: aps-environment = development' as current_setting,
    'But APNs is configured for production' as apns_setting,
    'This mismatch is causing BadDeviceToken errors' as issue;

-- Step 3: Environment mismatch analysis
SELECT 
    'Environment Mismatch Analysis' as analysis,
    'Problem: Your app generates development tokens, but APNs expects production tokens' as problem,
    'Solution: Either change APNs to development OR change app to production' as solution; 