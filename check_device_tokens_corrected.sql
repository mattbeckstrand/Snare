-- First, check the table structure
SELECT column_name, data_type, is_nullable
FROM information_schema.columns 
WHERE table_name = 'user_device_tokens'
ORDER BY ordinal_position;

-- Then check device tokens (without the platform column)
SELECT 
    udt.user_id,
    p.display_name,
    udt.device_token,
    udt.created_at
FROM user_device_tokens udt
JOIN profiles p ON udt.user_id = p.id
ORDER BY udt.created_at DESC;

-- Check if any device tokens exist at all
SELECT COUNT(*) as total_device_tokens
FROM user_device_tokens; 