-- Test Edge Function Directly
-- This bypasses the database function entirely

-- Step 1: Find your user ID
SELECT 
    'Your User Info' as check_type,
    id,
    display_name,
    username
FROM profiles 
WHERE username = 'your-username'  -- ⚠️ REPLACE WITH YOUR USERNAME
   OR display_name = 'Your Name'  -- ⚠️ REPLACE WITH YOUR NAME
ORDER BY created_at DESC
LIMIT 1;

-- Step 2: Check if you have device tokens
-- Replace 'YOUR_USER_ID' with the ID from step 1
SELECT 
    'Your Device Tokens' as check_type,
    COUNT(*) as token_count,
    array_agg(LEFT(device_token, 20) || '...') as token_previews
FROM user_device_tokens 
WHERE user_id = 'YOUR_USER_ID'::UUID;  -- ⚠️ REPLACE WITH YOUR USER ID

-- Step 3: Manual Edge Function Test Instructions
SELECT 
    'Manual Edge Function Test' as instruction,
    '1. Go to Supabase Dashboard → Edge Functions → send-push-notification' as step1,
    '2. Click "Invoke" button' as step2,
    '3. Use this JSON payload:' as step3,
    '{"userId": "YOUR_USER_ID", "title": "Direct Test", "body": "Testing edge function directly", "type": "test", "data": {"test": "direct"}, "badge": 1}' as payload,
    '4. Replace YOUR_USER_ID with your actual user ID' as step4; 