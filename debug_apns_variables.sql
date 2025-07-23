-- Debug APNs Environment Variables
-- This will help us identify which variables are missing or incorrect

-- The edge function checks for these 4 variables:
-- 1. APNS_KEY_ID
-- 2. APNS_TEAM_ID  
-- 3. APNS_PRIVATE_KEY
-- 4. APNS_BUNDLE_ID

-- Step 1: Test the function and see what mode it returns
SELECT 
    'APNs Variable Check' as test_name,
    send_push_notification(
        '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
        '🔍 APNs Debug',
        'Checking which APNs variables are missing',
        'follow',
        jsonb_build_object('debug', true),
        1
    ) as result;

-- Step 2: Check what the function mode tells us
SELECT 
    'Function Mode Analysis' as analysis,
    CASE 
        WHEN send_push_notification(
            '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
            'Mode Check',
            'Checking mode',
            'follow',
            jsonb_build_object('mode_check', true),
            1
        )->>'mode' = 'development' THEN '❌ Missing or invalid APNs variables'
        WHEN send_push_notification(
            '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
            'Mode Check', 
            'Checking mode',
            'follow',
            jsonb_build_object('mode_check', true),
            1
        )->>'mode' = 'apns' THEN '✅ APNs variables configured correctly'
        ELSE '❓ Unknown mode - check edge function logs'
    END as status;

-- Step 3: Manual verification steps
SELECT 
    'Manual Verification Steps' as step,
    '1. Go to Supabase Dashboard → Settings → Edge Functions' as step1,
    '2. Check Environment Variables section' as step2,
    '3. Verify these variables exist:' as step3,
    '   - APNS_KEY_ID' as var1,
    '   - APNS_TEAM_ID' as var2,
    '   - APNS_PRIVATE_KEY' as var3,
    '   - APNS_BUNDLE_ID' as var4,
    '4. Check that values are not empty' as step4; 