-- Add Test Device Token
-- This will add a test device token for the user to test push notifications

-- First, check if the user exists
DO $$
DECLARE
    user_exists BOOLEAN;
BEGIN
    SELECT EXISTS(SELECT 1 FROM profiles WHERE id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID) INTO user_exists;
    
    IF NOT user_exists THEN
        RAISE EXCEPTION 'User 97fd881a-4651-4793-a8d3-04d520406143 does not exist in profiles table';
    END IF;
    
    RAISE NOTICE '✅ User exists, proceeding with token insertion...';
END $$;

-- Insert a test device token (with fallback for missing columns)
INSERT INTO user_device_tokens (
    user_id, 
    device_token, 
    created_at
) VALUES (
    '97fd881a-4651-4793-a8d3-04d520406143'::UUID,
    'test-device-token-' || EXTRACT(EPOCH FROM NOW())::TEXT || '-' || FLOOR(RANDOM() * 1000)::TEXT,
    NOW()
) ON CONFLICT (user_id, device_token) DO NOTHING
RETURNING 
    id, 
    user_id, 
    LEFT(device_token, 20) || '...' as token_preview,
    COALESCE(platform, 'ios') as platform,
    COALESCE(is_active, true) as is_active,
    created_at;

-- Verify the token was added
SELECT 
    'VERIFICATION' as check_type,
    COUNT(*) as token_count,
    CASE 
        WHEN COUNT(*) > 0 THEN '✅ Test device token added successfully'
        ELSE '❌ Failed to add test device token'
    END as status
FROM user_device_tokens 
WHERE user_id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID; 